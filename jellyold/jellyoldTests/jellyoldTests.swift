import XCTest
@testable import jellyold

final class SubtitleTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() {
        super.setUp()
        suite = "jellyold.subtitle-tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private func parse(_ text: String) -> SubtitleTrack? {
        return SubtitleTrack.parse(Data(text.utf8))
    }

    func testParsesMultilinePolishTextAndLineEndings() {
        for newline in ["\n", "\r\n", "\r"] {
            let input = ["1", "00:00:01,250 --> 00:00:03,500", "Zażółć gęślą", "jaźń", "", "2", "00:00:05.1 --> 00:00:06.05", "Hello", ""].joined(separator: newline)
            guard let track = parse(input) else { XCTFail("Expected cues"); continue }
            XCTAssertEqual(track.cues.count, 2)
            XCTAssertEqual(track.cues[0].start, 1.25, accuracy: 0.0001)
            XCTAssertEqual(track.cues[0].end, 3.5, accuracy: 0.0001)
            XCTAssertEqual(track.cues[0].text, "Zażółć gęślą\njaźń")
            XCTAssertEqual(track.cues[1].start, 5.1, accuracy: 0.0001)
            XCTAssertEqual(track.cues[1].end, 6.05, accuracy: 0.0001)
        }
    }

    func testRemovesMarkupAndDecodesEscapes() {
        let track = parse("1\n00:00:01,000 --> 00:00:03,000\n<i>Hi</i> {\\an8}&lt;there&gt; &amp; \\Nnext\\hline\n")
        XCTAssertEqual(track?.cues.first?.text, "Hi <there> &\nnext line")
    }

    func testRejectsEmptyAndInvalidCues() {
        XCTAssertNil(parse(""))
        XCTAssertNil(parse("Not an SRT file"))
        XCTAssertNil(parse("1\n00:00:04,000 --> 00:00:02,000\nToo late\n"))
        XCTAssertNil(parse("1\n00:00:01,000 --> 00:00:02,000\n\n"))
    }

    func testTimingBoundariesOverlapAndSeeking() {
        let track = SubtitleTrack(cues: [
            SubtitleCue(start: 4, end: 6, text: "Second"),
            SubtitleCue(start: 1, end: 3, text: "First"),
            SubtitleCue(start: 2, end: 5, text: "Overlap")
        ])
        XCTAssertNil(track.text(at: 0.99))
        XCTAssertEqual(track.text(at: 1), "First")
        XCTAssertEqual(track.text(at: 2), "First\nOverlap")
        XCTAssertEqual(track.text(at: 3), "Overlap")
        XCTAssertEqual(track.text(at: 4), "Overlap\nSecond")
        XCTAssertEqual(track.text(at: 5), "Second")
        XCTAssertNil(track.text(at: 6))
        XCTAssertEqual(track.text(at: 1.5), "First") // seek backwards
        XCTAssertEqual(track.text(at: 4.5), "Overlap\nSecond") // seek forwards
    }

    func testDefaultStyleAndSizeScales() {
        var style = SubtitleStyle.load(from: defaults)
        XCTAssertEqual(style.size, 1); XCTAssertEqual(style.font, 0)
        XCTAssertTrue(style.bold); XCTAssertEqual(style.background, 0)
        XCTAssertEqual(style.shadow, 2); XCTAssertEqual(style.outline, 2)
        XCTAssertEqual(style.sizeScale, 1, accuracy: 0.001)
        style.size = 0; XCTAssertEqual(style.sizeScale, 0.8, accuracy: 0.001)
        style.size = 2; XCTAssertEqual(style.sizeScale, 1.2, accuracy: 0.001)
    }

    func testStyleRoundTripAndInvalidValues() {
        var style = SubtitleStyle()
        style.size = 2; style.font = 3; style.bold = false
        style.background = 4; style.shadow = 0; style.outline = 1
        style.save(to: defaults)
        let loaded = SubtitleStyle.load(from: defaults)
        XCTAssertEqual(loaded.size, 2); XCTAssertEqual(loaded.font, 3)
        XCTAssertFalse(loaded.bold); XCTAssertEqual(loaded.background, 4)
        XCTAssertEqual(loaded.shadow, 0); XCTAssertEqual(loaded.outline, 1)

        defaults.set(["size": -1, "font": 99, "background": 5, "shadow": -1,
                      "outline": "bad", "bold": "bad"], forKey: "subtitleAppearance")
        let fallback = SubtitleStyle.load(from: defaults)
        XCTAssertEqual(fallback.size, 1); XCTAssertEqual(fallback.font, 0)
        XCTAssertTrue(fallback.bold); XCTAssertEqual(fallback.background, 0)
        XCTAssertEqual(fallback.shadow, 2); XCTAssertEqual(fallback.outline, 2)

        defaults.set(["size": 0], forKey: "subtitleAppearance")
        let partial = SubtitleStyle.load(from: defaults)
        XCTAssertEqual(partial.size, 0); XCTAssertEqual(partial.font, 0)
        XCTAssertTrue(partial.bold); XCTAssertEqual(partial.shadow, 2)
    }

    func testSubtitleSelectionForTextImageOffAndOffline() {
        let text = MediaStream(json: ["Index": 1, "Type": "Subtitle", "IsTextSubtitleStream": NSNumber(value: true)])!
        let image = MediaStream(json: ["Index": 2, "Type": "Subtitle", "IsTextSubtitleStream": NSNumber(value: false)])!
        let streams = [text, image]
        if case .drawn(1)? = SubtitleChoice.select(index: 1, streams: streams) {} else { XCTFail("Text should use overlay") }
        if case .burnedIn(2)? = SubtitleChoice.select(index: 2, streams: streams) {} else { XCTFail("Image should be burned in") }
        XCTAssertNil(SubtitleChoice.select(index: nil, streams: streams))
        if case .drawn(1)? = SubtitleChoice.select(index: 1, streams: []) {} else { XCTFail("Saved offline text should use overlay") }
    }
}
