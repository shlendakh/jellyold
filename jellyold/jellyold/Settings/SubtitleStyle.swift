import Foundation
#if canImport(UIKit)
import UIKit
import CoreText
#endif

// Persist indices so invalid or old values can safely fall back to the original style.
struct SubtitleStyle {
    var size = 1, font = 0, background = 0, shadow = 2, outline = 2
    var bold = true
    private static let key = "subtitleAppearance"

    static func load(from defaults: UserDefaults = .standard) -> SubtitleStyle {
        let d = defaults.dictionary(forKey: key) ?? [:]
        func index(_ key: String, _ fallback: Int, _ max: Int) -> Int {
            guard let value = (d[key] as? NSNumber)?.intValue, value >= 0, value <= max else { return fallback }
            return value
        }
        var s = SubtitleStyle()
        s.size = index("size", 1, 2); s.font = index("font", 0, 3)
        s.background = index("background", 0, 4); s.shadow = index("shadow", 2, 3)
        s.outline = index("outline", 2, 3)
        s.bold = (d["bold"] as? NSNumber)?.boolValue ?? true
        return s
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(["size": size, "font": font, "background": background,
                                   "shadow": shadow, "outline": outline, "bold": bold] as [String: Any], forKey: SubtitleStyle.key)
    }

    var sizeScale: CGFloat { return [0.8, 1.0, 1.2][size] }

    #if canImport(UIKit)
    private static let registerFonts: Void = {
        for family in ["NotoSans", "NotoSerif", "NotoSansMono"] {
            for weight in ["Regular", "Bold"] {
                guard let path = Bundle.main.path(forResource: "\(family)-\(weight)", ofType: "ttf", inDirectory: "Fonts"),
                      let data = NSData(contentsOfFile: path),
                      let provider = CGDataProvider(data: data as CFData),
                      let font = CGFont(provider) else { continue }
                CTFontManagerRegisterGraphicsFont(font, nil)
            }
        }
    }()

    func uiFont(size: CGFloat) -> UIFont {
        guard font > 0 else { return bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size) }
        _ = SubtitleStyle.registerFonts
        let names = ["", "NotoSans", "NotoSerif", "NotoSansMono"]
        return UIFont(name: "\(names[font])-\(bold ? "Bold" : "Regular")", size: size)
            ?? (bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size))
    }
    #endif
}

