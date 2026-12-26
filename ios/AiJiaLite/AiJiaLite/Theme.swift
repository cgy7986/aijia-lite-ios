import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

/// 与原安卓版 MainActivity 中的颜色常量一一对应
enum C {
    static let bg = UIColor(hex: 0x2E7CF0)            // C_BG
    static let card = UIColor.white                   // C_CARD
    static let text = UIColor(hex: 0x1B2430)          // C_TEXT
    static let sub = UIColor(hex: 0x7C828C)           // C_SUB
    static let line = UIColor(hex: 0xECEEF2)          // C_LINE
    static let primary = UIColor(hex: 0x2E7CF0)       // C_PRIMARY
    static let green = UIColor(hex: 0x2EAD6B)         // C_GREEN
    static let red = UIColor(hex: 0xE05555)           // C_RED
    static let orange = UIColor(hex: 0xF2784B)        // C_ORANGE
    static let fieldBg = UIColor(hex: 0xF5F7FB)       // 输入框底色
    static let hint = UIColor(hex: 0xA9AFB8)          // 输入框占位文字
    static let iconBlueBg = UIColor(hex: 0xEAF2FF)    // 图标圆底(蓝)
    static let iconOrangeBg = UIColor(hex: 0xFFF0E6)  // 图标圆底(橙/童锁)
    static let timerOffText = UIColor(hex: 0xAEB4BE)  // 停用定时的标题色
    static let chevron = UIColor(hex: 0xB4BAC4)       // 列表箭头
    static let dim = UIColor(hex: 0x000000, alpha: 0.6)
    static let toastBg = UIColor(hex: 0x222427, alpha: 0.9)
}

func font(_ size: CGFloat, bold: Bool = false) -> UIFont {
    return UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
}
