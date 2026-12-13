import SwiftUI
import UIKit

/// WashU brand palette (marcomm.washu.edu/brand-color-palette).
/// Red leads; green only marks "open"; coral stands in for red in dark mode,
/// where #BA0C2F on black is too low-contrast (~1.9:1) to read as a tint.
enum Theme {
    static let red = Color(hex: 0xBA0C2F)
    static let darkRed = Color(hex: 0x971B2F)

    /// Tint for controls and accents: WashU Red, Coral in dark mode.
    static let accent = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(hex: 0xFF6D6A) : UIColor(hex: 0xBA0C2F) })

    /// "Open" dot and text: WashU Green, lightened in dark mode.
    static let open = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(hex: 0x5DBB7A) : UIColor(hex: 0x215732) })

    static let titleFont = Font.system(size: 21, weight: .semibold, design: .serif)
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(UIColor(hex: hex)) }
}
