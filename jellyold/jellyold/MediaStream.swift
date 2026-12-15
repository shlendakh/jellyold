import Foundation

// MARK: - MediaStream

struct MediaStream {
    let index: Int
    let type: String        // "Audio" or "Subtitle"
    let language: String?
    let displayTitle: String
    let isDefault: Bool
    let isExternal: Bool
    // A subtitle the server can hand over as text (SRT, ASS, VTT, mov_text…), which the
    // player draws itself; an image one (PGS, VobSub) has to be painted into the video.
    let isTextSubtitle: Bool

    var isAudio: Bool    { type == "Audio" }
    var isSubtitle: Bool { type == "Subtitle" }

    init?(json: [String: Any]) {
        guard let index = json["Index"] as? Int,
              let type = json["Type"] as? String,
              (type == "Audio" || type == "Subtitle") else { return nil }
        self.index = index
        self.type = type
        self.language = json["Language"] as? String
        self.displayTitle = json["DisplayTitle"] as? String
            ?? json["Language"] as? String
            ?? "Track \(index)"
        // NSNumber path: a bare `as? Bool` silently fails on the 5.1.5 runtime.
        self.isDefault  = (json["IsDefault"]  as? NSNumber)?.boolValue ?? false
        self.isExternal = (json["IsExternal"] as? NSNumber)?.boolValue ?? false
        self.isTextSubtitle = (json["IsTextSubtitleStream"] as? NSNumber)?.boolValue ?? false
    }
}
