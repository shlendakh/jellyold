import Foundation

// MARK: - SubtitleChoice
//
// How the player shows the subtitle picked on the detail page. A text track (SRT, ASS, VTT,
// mov_text…) is fetched as a file and drawn over the video by the app, so the video can
// stream untouched. An image track (PGS, VobSub) can't become text: the server paints it
// into the picture, which means converting the video.

enum SubtitleChoice {
    case drawn(Int)
    case burnedIn(Int)

    static func select(index: Int?, streams: [MediaStream]) -> SubtitleChoice? {
        guard let index = index else { return nil }
        if let stream = streams.first(where: { $0.index == index }), !stream.isTextSubtitle {
            return .burnedIn(index)
        }
        return .drawn(index)
    }

    var index: Int {
        switch self {
        case .drawn(let index), .burnedIn(let index): return index
        }
    }
}

// MARK: - SubtitleTrack

struct SubtitleCue {
    let start: Double
    let end: Double
    let text: String
}

final class SubtitleTrack {
    let cues: [SubtitleCue]

    init(cues: [SubtitleCue]) {
        self.cues = cues.sorted { $0.start < $1.start }
    }

    // The text on screen at `time`, nil for none. Cues can overlap (two people talking);
    // those show together, the earlier one on top.
    func text(at time: Double) -> String? {
        // The last cue starting at or before `time`.
        var low = 0, high = cues.count - 1, last = -1
        while low <= high {
            let mid = (low + high) / 2
            if cues[mid].start <= time { last = mid; low = mid + 1 } else { high = mid - 1 }
        }
        guard last >= 0 else { return nil }
        var lines: [String] = []
        // An overlapping cue started shortly before; a few back is plenty.
        for i in max(0, last - 8)...last where cues[i].end > time {
            lines.append(cues[i].text)
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    // MARK: Parsing
    //
    // NSString calls only: stepping through a Swift String is far too slow on the A5 with
    // the 5.1.5 runtime.

    // Markup the label can't show: HTML-style tags (<i>, <font size="20"> from mov_text)
    // and ASS override blocks ({\an8}).
    private static let markup = try? NSRegularExpression(pattern: "<[^>]*>|\\{\\\\[^}]*\\}", options: [])
    private static let timeSeparators = CharacterSet(charactersIn: ":,.")
    private static let nonDigits = CharacterSet.decimalDigits.inverted

    static func parse(_ data: Data) -> SubtitleTrack? {
        guard let raw = NSString(data: data, encoding: String.Encoding.utf8.rawValue)
                ?? NSString(data: data, encoding: String.Encoding.isoLatin1.rawValue) else { return nil }
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n")
        text = (text as NSString).replacingOccurrences(of: "\r", with: "\n")
        if let markup = markup {
            text = markup.stringByReplacingMatches(in: text, options: [],
                                                   range: NSRange(location: 0, length: (text as NSString).length),
                                                   withTemplate: "")
        }
        // After the tags, so an escaped "<" can't become one.
        for (from, to) in [("\\N", "\n"), ("\\n", "\n"), ("\\h", " "),
                           ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&amp;", "&")] {
            text = (text as NSString).replacingOccurrences(of: from, with: to)
        }

        // A timing line opens a cue, its text runs to the next blank line. The counter line
        // before a timing line is skipped, even with the blank line before it missing.
        var cues: [SubtitleCue] = []
        var open: OpenCue?
        func close() {
            if let cue = open, !cue.lines.isEmpty {
                cues.append(SubtitleCue(start: cue.start, end: cue.end, text: cue.lines.joined(separator: "\n")))
            }
            open = nil
        }
        for line in (text as NSString).components(separatedBy: "\n") {
            let trimmed = (line as NSString).trimmingCharacters(in: .whitespaces)
            if (trimmed as NSString).range(of: "-->").location != NSNotFound,
               let times = timing(trimmed) {
                if let last = open?.lines.last,
                   (last as NSString).rangeOfCharacter(from: nonDigits).location == NSNotFound {
                    open?.lines.removeLast()
                }
                close()
                open = OpenCue(start: times.start, end: times.end, lines: [])
            } else if trimmed.isEmpty {
                close()
            } else {
                open?.lines.append(trimmed)
            }
        }
        close()
        return cues.isEmpty ? nil : SubtitleTrack(cues: cues)
    }

    private struct OpenCue {
        let start: Double
        let end: Double
        var lines: [String]
    }

    // "00:28:06,123 --> 00:28:08,456", position hints after the end time ignored.
    private static func timing(_ line: String) -> (start: Double, end: Double)? {
        let sides = (line as NSString).components(separatedBy: "-->")
        guard sides.count == 2, let start = seconds(sides[0]), let end = seconds(sides[1]),
              end > start else { return nil }
        return (start, end)
    }

    // "01:02:03,456" or "01:02:03.456"; the hours may be missing.
    private static func seconds(_ field: String) -> Double? {
        let trimmed = (field as NSString).trimmingCharacters(in: .whitespaces)
        let time = (trimmed as NSString).components(separatedBy: " ")[0]
        let parts = (time as NSString).components(separatedBy: timeSeparators)
        guard parts.count == 3 || parts.count == 4 else { return nil }
        let values = parts.map { Double(($0 as NSString).integerValue) }
        // "5" is 500 ms, "05" is 50 ms.
        let digits = (parts[parts.count - 1] as NSString).length
        let fraction = values[values.count - 1] / pow(10, Double(digits))
        let hours = parts.count == 4 ? values[0] : 0
        let minutes = values[values.count - 3]
        return hours * 3600 + minutes * 60 + values[values.count - 2] + fraction
    }
}

