import SwiftUI

extension Color {
    /// Makes a color from a hex string such as "C74D29" or "#C74D29".
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

/// Every color in the app comes from here, so the whole app stays consistent.
/// The values match the Figma file (see docs/DESIGN_NOTES.md).
enum Theme {
    // Core
    static let background = Color.white
    static let ink = Color(hex: "202322")        // text, dark chips, primary buttons
    static let muted = Color(hex: "686c69")      // secondary text
    static let accent = Color(hex: "C74D29")     // active tab, pins, progress
    static let link = Color(hex: "AA4E2C")       // text links
    static let surface = Color(hex: "F3F4F0")    // cards and input fields
    static let divider = Color(hex: "E6E7E3")
    static let teal = Color(hex: "133C50")       // icons and markers
    static let danger = Color(hex: "BD4747")

    // Status colors
    static let late = Color(hex: "A75C18")
    static let ghostBackground = Color(hex: "FBF1EA")
    static let ghostPill = Color(hex: "FCEDE3")
    static let ghostText = Color(hex: "A84620")
    static let goodBackground = Color(hex: "E6F1E7")
    static let goodText = Color(hex: "2F6B44")

    // US air quality scale: Good, Moderate, Unhealthy for sensitive groups, Unhealthy, Very unhealthy, Hazardous
    static let aqiBands: [Color] = ["6DAD7E", "D6BC55", "E59857", "CB6D63", "9C7CA8", "82556B"].map { Color(hex: $0) }
    static let aqiPillBackgrounds: [Color] = ["E6F1E7", "F6F0D2", "FBE7D3", "F6DCD9", "EADFF0", "ECD9E2"].map { Color(hex: $0) }
    static let aqiPillTexts: [Color] = ["2F6B44", "7A6410", "9A5413", "9D3A31", "6B4A7A", "6A3550"].map { Color(hex: $0) }
}

/// Type styles. They use the rounded system font and scale with the user's text size setting.
enum AppFont {
    static let pageTitle = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let sectionTitle = Font.system(.title3, design: .rounded).weight(.bold)
    static let rowTitle = Font.system(.headline, design: .rounded)
    static let body = Font.system(.subheadline, design: .rounded)
    static let secondary = Font.system(.footnote, design: .rounded)
    static let caption = Font.system(.caption, design: .rounded)
    static let tiny = Font.system(.caption2, design: .rounded)

    /// Big numbers such as the temperature. Fixed size on purpose; the view shrinks it if needed.
    static func display(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .semibold, design: .rounded)
    }
}
