import UIKit

/// 通用弹窗（对应原 SwiftUI 的 ModalOverlay）：半透明遮罩 + 居中白卡片。
/// 卡片内自上而下：可选标题 → content → 右下角按钮行（可选 neg / pos）。
final class ModalView: UIView {

    private let card = UIView()
    private var centerY: NSLayoutConstraint!
    private var keyboardObserver: NSObjectProtocol?

    init(title: String,
         content: UIView,
         negText: String? = nil,
         posText: String? = nil,
         onNeg: (() -> Void)? = nil,
         onPos: (() -> Void)? = nil) {
        super.init(frame: .zero)

        backgroundColor = C.dim
        translatesAutoresizingMaskIntoConstraints = false

        card.backgroundColor = .white
        card.layer.cornerRadius = 12
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        let stack = makeVStack([], spacing: 0)
        card.addSubview(stack)

        centerY = card.centerYAnchor.constraint(equalTo: centerYAnchor)
        let topGuard = card.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 60)
        topGuard.priority = UILayoutPriority(750)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            centerY,
            topGuard,
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10)
        ])

        if !title.isEmpty {
            let tl = makeLabel(title, size: 16, bold: true, color: C.text)
            stack.addArrangedSubview(padded(tl, b: 6))
        }

        content.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(content)

        // 按钮行
        var items: [UIView] = [makeSpacer()]
        if let neg = negText {
            let b = makeTextButton(neg, size: 14, color: C.sub, hPad: 10, vPad: 8)
            b.addTarget(self, action: #selector(tapNeg), for: .touchUpInside)
            negHandler = onNeg
            items.append(b)
        }
        if let pos = posText {
            let b = makeTextButton(pos, size: 14, color: C.primary, bold: true, hPad: 10, vPad: 8)
            b.addTarget(self, action: #selector(tapPos), for: .touchUpInside)
            items.append(b)
        }
        let row = makeHStack(items, spacing: 0, alignment: .center)
        row.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(padded(row, t: 8))

        // 键盘弹出时把卡片上移，避免输入框被遮挡
        keyboardObserver = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            queue: .main) { [weak self] note in
                guard let self = self else { return }
                guard let fr = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                let screenH = UIScreen.main.bounds.height
                let visible = max(0, screenH - fr.origin.y)
                let shift = min(visible * 0.5, 150)
                self.centerY.constant = -shift
                self.layoutIfNeeded()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let o = keyboardObserver {
            NotificationCenter.default.removeObserver(o)
        }
    }

    private var negHandler: (() -> Void)?
    private var posHandler: (() -> Void)?

    func setNegHandler(_ h: (() -> Void)?) { negHandler = h }
    func setPosHandler(_ h: (() -> Void)?) { posHandler = h }

    @objc private func tapNeg() {
        negHandler?()
    }

    @objc private func tapPos() {
        posHandler?()
    }
}
