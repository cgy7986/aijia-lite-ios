import UIKit

// MARK: - 基础构造辅助（对应原 SwiftUI 组件库）

func makeLabel(_ text: String, size: CGFloat, bold: Bool = false, color: UIColor) -> UILabel {
    let l = UILabel()
    l.text = text
    l.font = font(size, bold: bold)
    l.textColor = color
    l.numberOfLines = 1
    l.translatesAutoresizingMaskIntoConstraints = false
    return l
}

/// 给任意视图套一层内边距容器（等价于 SwiftUI 的 .padding）
func padded(_ v: UIView, l: CGFloat = 0, r: CGFloat = 0, t: CGFloat = 0, b: CGFloat = 0) -> UIView {
    let c = UIView()
    c.backgroundColor = .clear
    v.translatesAutoresizingMaskIntoConstraints = false
    c.addSubview(v)
    NSLayoutConstraint.activate([
        v.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: l),
        v.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -r),
        v.topAnchor.constraint(equalTo: c.topAnchor, constant: t),
        v.bottomAnchor.constraint(equalTo: c.bottomAnchor, constant: -b)
    ])
    return c
}

func makeVStack(_ views: [UIView], spacing: CGFloat = 0, alignment: UIStackView.Alignment = .fill) -> UIStackView {
    let s = UIStackView(arrangedSubviews: views)
    s.axis = .vertical
    s.spacing = spacing
    s.alignment = alignment
    s.translatesAutoresizingMaskIntoConstraints = false
    return s
}

func makeHStack(_ views: [UIView], spacing: CGFloat = 0, alignment: UIStackView.Alignment = .fill, distribution: UIStackView.Distribution = .fill) -> UIStackView {
    let s = UIStackView(arrangedSubviews: views)
    s.axis = .horizontal
    s.spacing = spacing
    s.alignment = alignment
    s.distribution = distribution
    s.translatesAutoresizingMaskIntoConstraints = false
    return s
}

/// 弹性空白占位（把后续控件顶到右侧）
func makeSpacer() -> UIView {
    let v = UIView()
    v.backgroundColor = .clear
    v.translatesAutoresizingMaskIntoConstraints = false
    v.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
    v.setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)
    return v
}

/// 弹窗内的小标题（对应 smallLabel）
func makeSectionLabel(_ text: String) -> UIView {
    return padded(makeLabel(text, size: 12, color: C.sub), t: 12, b: 6)
}

// MARK: - 按钮

/// 按下变淡的按钮（对应 SwiftUI 的 PressOpacityStyle）
final class TapButton: UIButton {
    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.62 : 1.0 }
    }
}

/// 实心主色按钮（登录 / 保存 / 打开状态下的控制按钮）
func makeSolidButton(_ title: String, fontSize: CGFloat = 15, hPad: CGFloat = 16, vPad: CGFloat = 11) -> TapButton {
    let b = TapButton(type: .custom)
    b.setTitle(title, for: .normal)
    b.setTitleColor(.white, for: .normal)
    b.titleLabel?.font = font(fontSize, bold: true)
    b.backgroundColor = C.primary
    b.layer.cornerRadius = 8
    b.contentEdgeInsets = UIEdgeInsets(top: vPad, left: hPad, bottom: vPad, right: hPad)
    b.translatesAutoresizingMaskIntoConstraints = false
    return b
}

/// 白底描边按钮（获取验证码 / 添加定时 / 倒计时 / 快捷分钟等）
func makeOutlineButton(_ title: String, fontSize: CGFloat = 14, textColor: UIColor = C.primary, bold: Bool = false, hPad: CGFloat = 14, vPad: CGFloat = 9) -> TapButton {
    let b = TapButton(type: .custom)
    b.setTitle(title, for: .normal)
    b.setTitleColor(textColor, for: .normal)
    b.titleLabel?.font = font(fontSize, bold: bold)
    b.backgroundColor = .white
    b.layer.cornerRadius = 8
    b.layer.borderWidth = 1
    b.layer.borderColor = C.line.cgColor
    b.contentEdgeInsets = UIEdgeInsets(top: vPad, left: hPad, bottom: vPad, right: hPad)
    b.translatesAutoresizingMaskIntoConstraints = false
    return b
}

/// 纯文字按钮（退出 / 刷新 / 设备信息 / 弹窗操作）
func makeTextButton(_ title: String, size: CGFloat = 13, color: UIColor = .white, bold: Bool = false, hPad: CGFloat = 10, vPad: CGFloat = 8) -> TapButton {
    let b = TapButton(type: .custom)
    b.setTitle(title, for: .normal)
    b.setTitleColor(color, for: .normal)
    b.titleLabel?.font = font(size, bold: bold)
    b.contentEdgeInsets = UIEdgeInsets(top: vPad, left: hPad, bottom: vPad, right: hPad)
    b.translatesAutoresizingMaskIntoConstraints = false
    return b
}

/// 纯图标按钮（返回 / 删除定时）
func makeIconButton(icon: Int, color: UIColor, size: CGFloat = 18, hPad: CGFloat = 12, vPad: CGFloat = 8) -> TapButton {
    let b = TapButton(type: .custom)
    let iv = LineIconView(type: icon, color: color)
    iv.translatesAutoresizingMaskIntoConstraints = false
    iv.isUserInteractionEnabled = false
    b.addSubview(iv)
    NSLayoutConstraint.activate([
        iv.widthAnchor.constraint(equalToConstant: size),
        iv.heightAnchor.constraint(equalToConstant: size),
        iv.centerXAnchor.constraint(equalTo: b.centerXAnchor),
        iv.centerYAnchor.constraint(equalTo: b.centerYAnchor),
        b.widthAnchor.constraint(equalToConstant: size + hPad * 2),
        b.heightAnchor.constraint(equalToConstant: size + vPad * 2)
    ])
    b.translatesAutoresizingMaskIntoConstraints = false
    return b
}

/// 分段按钮（对应 segButton）：选中态主色实心白字加粗，未选白底描边
func makeSegButton(_ title: String) -> TapButton {
    let b = TapButton(type: .custom)
    b.setTitle(title, for: .normal)
    b.titleLabel?.font = font(14)
    b.layer.cornerRadius = 8
    b.contentEdgeInsets = UIEdgeInsets(top: 9, left: 8, bottom: 9, right: 8)
    b.translatesAutoresizingMaskIntoConstraints = false
    styleSegButton(b, active: false)
    return b
}

func styleSegButton(_ b: UIButton, active: Bool) {
    b.backgroundColor = active ? C.primary : .white
    b.setTitleColor(active ? .white : C.text, for: .normal)
    b.titleLabel?.font = font(14, bold: active)
    b.layer.borderWidth = active ? 0 : 1
    b.layer.borderColor = C.line.cgColor
    b.invalidateIntrinsicContentSize()
}

/// 登录页顶部 Tab（对应 tabItem）
final class TabButton: UIControl {
    private let titleLabel = UILabel()
    private let indicator = UIView()

    var isActive: Bool = false {
        didSet { applyStyle() }
    }

    init(title: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = title
        titleLabel.textAlignment = .center
        titleLabel.isUserInteractionEnabled = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        indicator.backgroundColor = C.primary
        indicator.isUserInteractionEnabled = false
        indicator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(indicator)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            indicator.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            indicator.leadingAnchor.constraint(equalTo: leadingAnchor),
            indicator.trailingAnchor.constraint(equalTo: trailingAnchor),
            indicator.heightAnchor.constraint(equalToConstant: 2),
            indicator.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        applyStyle()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.62 : 1.0 }
    }

    private func applyStyle() {
        titleLabel.font = font(15, bold: isActive)
        titleLabel.textColor = isActive ? C.text : C.sub
        indicator.isHidden = !isActive
    }
}

// MARK: - 输入框

/// 带内边距的输入框（占位文字颜色、边框、底色与原 SwiftUI AijiaField 一致）
final class AijiaTextField: UITextField {
    var insets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)

    private func insetRect(_ b: CGRect) -> CGRect {
        return CGRect(x: b.origin.x + insets.left,
                      y: b.origin.y + insets.top,
                      width: max(0, b.size.width - insets.left - insets.right),
                      height: max(0, b.size.height - insets.top - insets.bottom))
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect { return insetRect(bounds) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { return insetRect(bounds) }
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect { return insetRect(bounds) }
}

func makeField(placeholder: String, keyboard: UIKeyboardType = .default, secure: Bool = false) -> AijiaTextField {
    let f = AijiaTextField()
    f.font = font(15)
    f.textColor = C.text
    f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: C.hint])
    f.keyboardType = keyboard
    f.isSecureTextEntry = secure
    f.autocorrectionType = .no
    f.autocapitalizationType = .none
    f.backgroundColor = C.fieldBg
    f.layer.cornerRadius = 8
    f.layer.borderWidth = 1
    f.layer.borderColor = C.line.cgColor
    f.tintColor = C.primary
    f.translatesAutoresizingMaskIntoConstraints = false
    f.heightAnchor.constraint(equalToConstant: 44).isActive = true
    return f
}

/// 两位数字输入框（添加定时里的“时 / 分”）
func makeNumField(placeholder: String) -> AijiaTextField {
    let f = AijiaTextField()
    f.font = font(20)
    f.textColor = C.text
    f.textAlignment = .center
    f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: C.hint])
    f.keyboardType = .numberPad
    f.autocorrectionType = .no
    f.autocapitalizationType = .none
    f.backgroundColor = C.fieldBg
    f.layer.cornerRadius = 8
    f.layer.borderWidth = 1
    f.layer.borderColor = C.line.cgColor
    f.tintColor = C.primary
    f.translatesAutoresizingMaskIntoConstraints = false
    f.heightAnchor.constraint(equalToConstant: 44).isActive = true
    return f
}

/// 数字过滤为最多两位（对应 NumField 的 onChange）
func clampDigits(_ tf: UITextField) {
    let digits = (tf.text ?? "").filter { $0.isNumber }
    let trimmed = String(digits.prefix(2))
    if trimmed != (tf.text ?? "") { tf.text = trimmed }
}
