import UIKit

/// 可控制开关卡片（对应原 SwiftUI controlCard）
final class ControlCardView: UIView {

    private let item: ControlItem
    var onToggle: ((ControlItem) -> Void)?

    init(item: ControlItem) {
        self.item = item
        super.init(frame: .zero)
        backgroundColor = .white
        layer.cornerRadius = 14
        translatesAutoresizingMaskIntoConstraints = false

        let isLock = item.label == "童锁"
        let on = item.value == "1"

        let circle = IconCircleView(iconType: isLock ? 1 : 0,
                                    iconColor: isLock ? C.orange : C.primary,
                                    bgColor: isLock ? C.iconOrangeBg : C.iconBlueBg)

        let title = makeLabel(item.label, size: 17, color: C.text)
        title.setContentCompressionResistancePriority(UILayoutPriority(250), for: .horizontal)

        let statusText: String
        let statusColor: UIColor
        if isLock {
            statusText = on ? "已锁定，插座按键失效" : "未锁定"
            statusColor = on ? C.orange : C.sub
        } else {
            statusText = on ? "已开启" : "已关闭"
            statusColor = on ? C.green : C.sub
        }
        let status = makeLabel(statusText, size: 12, color: statusColor)
        status.adjustsFontSizeToFitWidth = true
        status.minimumScaleFactor = 0.75
        status.setContentCompressionResistancePriority(UILayoutPriority(250), for: .horizontal)

        let texts = makeVStack([title, status], spacing: 2)

        let btnTitle = isLock ? (on ? "解锁" : "锁定") : (on ? "关闭" : "打开")
        let btn: TapButton
        if on {
            btn = makeOutlineButton(btnTitle, fontSize: 14, textColor: C.text, hPad: 14, vPad: 9)
        } else {
            btn = makeSolidButton(btnTitle, fontSize: 14, hPad: 14, vPad: 9)
        }
        btn.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        btn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        btn.addTarget(self, action: #selector(tapToggle), for: .touchUpInside)

        addSubview(circle)
        addSubview(texts)
        addSubview(btn)
        NSLayoutConstraint.activate([
            circle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            circle.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            circle.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            circle.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.leadingAnchor.constraint(equalTo: circle.trailingAnchor, constant: 12),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: btn.leadingAnchor, constant: -8),
            btn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            btn.centerYAnchor.constraint(equalTo: centerYAnchor),
            btn.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapToggle() {
        onToggle?(item)
    }
}

/// 定时任务卡片（对应原 SwiftUI timerCard）
final class TimerCardView: UIView {

    private let task: TimerTask
    var onToggle: ((TimerTask) -> Void)?
    var onDelete: ((TimerTask) -> Void)?

    init(task: TimerTask) {
        self.task = task
        super.init(frame: .zero)
        backgroundColor = .white
        layer.cornerRadius = 14
        translatesAutoresizingMaskIntoConstraints = false

        let timeLabel = makeLabel(task.timeText, size: 19, bold: true, color: task.enabled ? C.text : C.timerOffText)
        timeLabel.setContentCompressionResistancePriority(UILayoutPriority(250), for: .horizontal)
        let descText = task.desc + " · " + (task.actOn ? "打开设备" : "关闭设备")
        let descLabel = makeLabel(descText, size: 12, color: C.sub)
        descLabel.lineBreakMode = .byTruncatingTail
        descLabel.setContentCompressionResistancePriority(UILayoutPriority(250), for: .horizontal)
        let texts = makeVStack([timeLabel, descLabel], spacing: 3)

        let toggleBtn = makeTextButton(task.enabled ? "已启用" : "已停用",
                                       size: 13,
                                       color: task.enabled ? C.primary : C.sub,
                                       hPad: 10, vPad: 8)
        toggleBtn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        toggleBtn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        toggleBtn.addTarget(self, action: #selector(tapToggle), for: .touchUpInside)

        let delBtn = makeIconButton(icon: 8, color: C.red, size: 14, hPad: 10, vPad: 8)
        delBtn.addTarget(self, action: #selector(tapDelete), for: .touchUpInside)

        addSubview(texts)
        addSubview(toggleBtn)
        addSubview(delBtn)
        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            texts.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            texts.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: toggleBtn.leadingAnchor, constant: -4),
            toggleBtn.centerYAnchor.constraint(equalTo: centerYAnchor),
            delBtn.leadingAnchor.constraint(equalTo: toggleBtn.trailingAnchor, constant: 0),
            delBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            delBtn.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapToggle() {
        onToggle?(task)
    }

    @objc private func tapDelete() {
        onDelete?(task)
    }
}
