import UIKit

extension SubtitleTrack {
    // MARK: Loading

    private static let parseQueue = DispatchQueue(label: "com.jellyold.subtitles")

    // The whole track as SRT, which Jellyfin converts any text track to. The 0 is the start
    // position: cue times count from the start of the file, like the player's clock.
    static func remoteURL(itemId: String, index: Int) -> String? {
        guard let serverURL = JellyfinServer.serverURL else { return nil }
        return "\(serverURL)/Videos/\(itemId)/\(itemId)/Subtitles/\(index)/0/Stream.srt"
    }

    // From the copy saved with a download when there is one, else from the server.
    // Completion on the main thread, nil when it couldn't be fetched or read.
    static func load(itemId: String, index: Int, completion: @escaping (SubtitleTrack?) -> Void) {
        let began = CFAbsoluteTimeGetCurrent()
        // Runs on parseQueue.
        let finish: (Data?, String) -> Void = { data, source in
            let track = data.flatMap(parse)
            let ms = Int((CFAbsoluteTimeGetCurrent() - began) * 1000)
            if let track = track {
                DebugLog.shared.log("Subtitles", "track \(index) from \(source): \(track.cues.count) cues in \(ms) ms")
            } else {
                DebugLog.shared.log("Subtitles", "track \(index) from \(source) FAILED (\(data?.count ?? 0) bytes) after \(ms) ms")
            }
            DispatchQueue.main.async { completion(track) }
        }
        if DownloadManager.subtitleIndex(for: itemId) == index {
            let path = DownloadManager.subtitlePath(for: itemId)
            parseQueue.async { finish(FileManager.default.contents(atPath: path), "download") }
            return
        }
        guard let url = remoteURL(itemId: itemId, index: index) else { completion(nil); return }
        CurlFetcher.fetchData(url: url, headers: ["Authorization": JellyfinServer.authHeader()]) { data in
            parseQueue.async { finish(data, "server") }
        }
    }

}

// MARK: - SubtitleOverlayView
//
// The current cue near the bottom of the picture, white with a dark outline. It fills its
// host and ignores touches, so taps still reach the player's controls under it. While the
// player's own controls show, it sits just above them.

final class SubtitleOverlayView: UIView {
    private let label = UILabel()
    private let captionBackground = UIView()
    private var fontSize: CGFloat = 0
    private var style = SubtitleStyle.load()

    func updateStyle(_ style: SubtitleStyle) {
        self.style = style
        render()
    }

    var text: String? {
        didSet { if text != oldValue { render() } }
    }

    // Top of the player's bottom controls in this view, nil while they're faded out.
    private var controlsTop: CGFloat? {
        didSet {
            guard !label.isHidden else { return }      // placed when the next cue renders
            UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .curveEaseOut],
                           animations: { self.place() }, completion: nil)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.numberOfLines = 0
        label.backgroundColor = .clear
        label.isHidden = true
        captionBackground.isHidden = true
        addSubview(captionBackground)
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Follows the width: about 19 pt on a phone in landscape, 31–34 pt on an iPad.
        let size = max(15, min(34, (bounds.width * 0.04).rounded()))
        if size != fontSize {
            fontSize = size
            render()
        } else {
            place()
        }
    }

    private func render() {
        guard let text = text, !text.isEmpty, fontSize > 0 else {
            label.attributedText = nil
            label.isHidden = true
            captionBackground.isHidden = true
            return
        }
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(style.shadow == 0 ? 0 : 1)
        shadow.shadowOffset = CGSize(width: 0, height: style.shadow == 0 ? 0 : 1)
        shadow.shadowBlurRadius = [0, 1.5, 3, 5][style.shadow]
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: style.uiFont(size: fontSize * style.sizeScale),
            .foregroundColor: UIColor.white,
            // Negative: outlined and filled, so it reads over a bright scene too.
            .strokeColor: UIColor.black,
            .strokeWidth: [0.0, -1.5, -3.0, -5.0][style.outline],
            .shadow: shadow,
            .paragraphStyle: paragraph
        ])
        label.isHidden = false
        captionBackground.backgroundColor = UIColor(white: 0, alpha: CGFloat(style.background) * 0.25)
        captionBackground.isHidden = style.background == 0
        place()
    }

    private func place() {
        guard !label.isHidden else { return }
        let width = bounds.width * 0.9
        let measured = label.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        let height = measured.height
        var bottom = bounds.height - max(10, bounds.height * 0.06)
        if let top = controlsTop { bottom = min(bottom, top - 8) }
        label.frame = CGRect(x: (bounds.width - width) / 2, y: bottom - height,
                             width: width, height: height)
        let backgroundWidth = min(width, measured.width + 12)
        captionBackground.frame = CGRect(x: (bounds.width - backgroundWidth) / 2,
                                         y: bottom - height - 2, width: backgroundWidth, height: height + 4)
    }

    // MARK: Keeping clear of the player's controls
    //
    // Neither MPMoviePlayerController nor AVPlayerViewController says when its controls show,
    // so look for them: buttons and sliders inside `playerView` that are on screen in the
    // lower half, each widened to the largest box around it still wholly in that half (the
    // bar behind the buttons). Public view properties only; finding nothing leaves the
    // subtitle where it always sits.

    // Runs 10 times a second while a line shows. How long one look takes goes in the log
    // with each change, to tell whether that's worth making rarer: rarer means the line
    // moves out of the way of the controls later.
    func keepClear(of playerView: UIView) {
        let began = CACurrentMediaTime()
        var found: (top: CGFloat, box: UIView)?
        findControls(in: playerView, root: playerView, found: &found)
        let top = found.map { $0.top.rounded() }
        // A bar sliding in reports a new top every tick; small steps aren't worth a move.
        if let a = top, let b = controlsTop, abs(a - b) < 4 { return }
        if top == nil && controlsTop == nil { return }
        let took = String(format: "%.2f ms", (CACurrentMediaTime() - began) * 1000)
        if let f = found {
            DebugLog.shared.log("Subtitles", "controls showing, top \(Int(f.top)) of \(Int(bounds.height)) (\(NSStringFromClass(type(of: f.box)))), looked in \(took)")
        } else {
            DebugLog.shared.log("Subtitles", "controls hidden, looked in \(took)")
        }
        controlsTop = top
    }

    private func findControls(in view: UIView, root: UIView, found: inout (top: CGFloat, box: UIView)?) {
        if view === self || view.isHidden || view.alpha < 0.01 { return }
        guard view is UIControl else {
            for sub in view.subviews { findControls(in: sub, root: root, found: &found) }
            return
        }
        let half = bounds.height * 0.5
        var rect = view.convert(view.bounds, to: self)
        guard rect.width > 0, rect.height > 0, rect.intersects(bounds), rect.midY > half else { return }
        var box: UIView = view
        var parent = view.superview
        while let p = parent, p !== root {
            let r = p.convert(p.bounds, to: self)
            if r.minY <= half { break }
            if r.height > 0 { rect = r; box = p }
            parent = p.superview
        }
        if let f = found, f.top <= rect.minY { return }
        found = (rect.minY, box)
    }
}

// MARK: - SubtitleTicker
//
// The timer target that moves the cues along. Timer retains its target, so this stands
// between the timer and the player screen rather than the screen itself.

final class SubtitleTicker: NSObject {
    private let tick: () -> Void
    init(_ tick: @escaping () -> Void) { self.tick = tick }
    @objc func fire() { tick() }
}
