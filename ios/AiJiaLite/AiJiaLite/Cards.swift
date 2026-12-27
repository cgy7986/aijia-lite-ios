import UIKit

/// 可控制开关卡片（对应原 SwiftUI controlCard）
/// 名称必须完整显示：标题抗压缩优先级提到 999、允许两行按字符换行，避免被右侧按钮挤压成 "ov…"。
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
        let isProtect = item.label.hasSuffix("保护") || item.label == "过流保护" || item.label == "过压保护"
        let isMemory = item.label == "断电记忆"
        let isLight = item.label == "灯光" || item.label.hasPrefix("灯光") || item.label == "指示灯"
        let on = item.value == "1"

        let iconType: Int
        let iconColor: UIColor
        let bgColor: UIColor
        if isLock {
            iconType = 1; iconColor = C.orange; bgColor = C.iconOrangeBg
        } else if isProtect || isMemory {
            iconType = 0; iconColor = C.orange; bgColor = C.iconOrangeBg
        } else if isLight {
            iconType = 0; iconColor = C.primary; bgColor = C.iconBlueBg
        } else {
            iconType = 0; iconColor = C.primary; bgColor = C.iconBlueBg
        }
        let circle = IconCircleView(iconType: iconType, iconColor: iconColor, bgColor: bgColor)

        let title = makeLabel(item.label, size: 17, color: C.text)
        title.numberOfLines = 2
        title.lineBreakMode = .byCharWrapping
        title.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        title.setContentCompressionResistancePriority(UILayoutPriority(999), for: .vertical)
        title.setContentHuggingPriority(UILayoutPriority(251), for: .horizontal)

        let statusText: String
        let statusColor: UIColor
        if isLock {
            statusText = on ? "已锁定，插座按键失效" : "未锁定"
            statusColor = on ? C.orange : C.sub
        } else if isMemory || isProtect {
            statusText = on ? "已开启" : "已关闭"
            statusColor = on ? C.green : C.sub
        } else {
            statusText = on ? "已开启" : "已关闭"
            statusColor = on ? C.green : C.sub
        }
        let status = makeLabel(statusText, size: 12, color: statusColor)
        status.numberOfLines = 2
        status.lineBreakMode = .byCharWrapping
        status.setContentCompressionResistancePriority(UILayoutPriority(998), for: .horizontal)

        let texts = makeVStack([title, status], spacing: 2)
        texts.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)

        let btnTitle = isLock ? (on ? "解锁" : "锁定") : (on ? "关闭" : "打开")
        let btn: TapButton
        if on {
            btn = makeOutlineButton(btnTitle, fontSize: 14, textColor: C.text, hPad: 14, vPad: 9)
        } else {
            btn = makeSolidButton(btnTitle, fontSize: 14, hPad: 14, vPad: 9)
        }
        btn.titleLabel?.numberOfLines = 1
        btn.widthAnchor.constraint(greaterThanOrEqualToConstant: 62).isActive = true
        btn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        btn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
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
            texts.trailingAnchor.constraint(lessThanOrEqualTo: btn.leadingAnchor, constant: -10),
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
/// 说明文字允许两行，名称/描述不再被右侧按钮挤压成 "每天 · …"。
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
        timeLabel.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        timeLabel.setContentHuggingPriority(UILayoutPriority(251), for: .horizontal)
        let descText = task.desc + " · " + (task.actOn ? "打开设备" : "关闭设备")
        let descLabel = makeLabel(descText, size: 12, color: C.sub)
        descLabel.numberOfLines = 2
        descLabel.lineBreakMode = .byCharWrapping
        descLabel.setContentCompressionResistancePriority(UILayoutPriority(900), for: .horizontal)
        let texts = makeVStack([timeLabel, descLabel], spacing: 3)

        let toggleBtn = makeTextButton(task.enabled ? "已启用" : "已停用",
                                       size: 13,
                                       color: task.enabled ? C.primary : C.sub,
                                       hPad: 10, vPad: 8)
        toggleBtn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        toggleBtn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        toggleBtn.addTarget(self, action: #selector(tapToggle), for: .touchUpInside)

        let delBtn = makeIconButton(icon: 8, color: C.red, size: 14, hPad: 10, vPad: 8)
        delBtn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        delBtn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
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

/// 用电统计卡片：实时电压 / 电流 / 功率 + 本次用电 + 累计用电（断电记忆）
final class UsageCardView: UIView {

    private let sourceLabel = UILabel()
    private let metricsBox = UIStackView()
    private let energyBox = UIStackView()
    private let emptyLabel = UILabel()
    private let noteLabel = UILabel()

    private let vVal = UILabel()
    private let cVal = UILabel()
    private let pVal = UILabel()
    private let cycleVal = UILabel()
    private let totalVal = UILabel()
    private var sepLine: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        layer.cornerRadius = 14
        translatesAutoresizingMaskIntoConstraints = false
        buildUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func buildUI() {
        let title = makeLabel("用电统计", size: 15, bold: true, color: C.text)
        title.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)

        sourceLabel.text = "读取中..."
        sourceLabel.font = font(11)
        sourceLabel.textColor = C.primary
        sourceLabel.textAlignment = .right
        sourceLabel.numberOfLines = 1
        sourceLabel.translatesAutoresizingMaskIntoConstraints = false
        sourceLabel.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        sourceLabel.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)

        let header = makeHStack([title, makeSpacer(), sourceLabel], spacing: 6, alignment: .center)

        // 三个指标列
        let vCol = makeMetric(title: "电压", unit: "V", valueLabel: vVal, color: C.primary)
        let cCol = makeMetric(title: "电流", unit: "A", valueLabel: cVal, color: C.orange)
        let pCol = makeMetric(title: "功率", unit: "W", valueLabel: pVal, color: C.green)
        metricsBox.axis = .horizontal
        metricsBox.spacing = 8
        metricsBox.distribution = .fillEqually
        metricsBox.alignment = .fill
        metricsBox.translatesAutoresizingMaskIntoConstraints = false
        for v in [vCol, cCol, pCol] { metricsBox.addArrangedSubview(v) }

        let sep = UIView()
        sep.backgroundColor = C.line
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
        sepLine = sep

        let cycleRow = makeEnergyRow("本次用电", valueLabel: cycleVal)
        let totalRow = makeEnergyRow("累计用电", valueLabel: totalVal)
        energyBox.axis = .vertical
        energyBox.spacing = 0
        energyBox.alignment = .fill
        energyBox.translatesAutoresizingMaskIntoConstraints = false
        energyBox.addArrangedSubview(cycleRow)
        energyBox.addArrangedSubview(totalRow)

        emptyLabel.text = "暂未读取到电压、电流等电气数据（该设备可能未提供计量功能）"
        emptyLabel.font = font(12)
        emptyLabel.textColor = C.sub
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        noteLabel.text = "本次用电：每次重新通电后从头统计；累计用电持续累加、不清零。"
        noteLabel.font = font(11)
        noteLabel.textColor = C.sub
        noteLabel.numberOfLines = 0
        noteLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = makeVStack([header, metricsBox, sep, energyBox, emptyLabel, noteLabel], spacing: 10)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
    }

    private func makeMetric(title: String, unit: String, valueLabel: UILabel, color: UIColor) -> UIView {
        valueLabel.text = "--"
        valueLabel.font = font(20, bold: true)
        valueLabel.textColor = color
        valueLabel.textAlignment = .center
        valueLabel.numberOfLines = 1
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.55
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        let t = makeLabel(title + " (" + unit + ")", size: 11, color: C.sub)
        t.textAlignment = .center
        return makeVStack([valueLabel, t], spacing: 2, alignment: .fill)
    }

    private func makeEnergyRow(_ title: String, valueLabel: UILabel) -> UIView {
        let t = makeLabel(title, size: 13, color: C.sub)
        t.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        valueLabel.font = font(17, bold: true)
        valueLabel.textColor = C.text
        valueLabel.textAlignment = .right
        valueLabel.numberOfLines = 1
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.6
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        valueLabel.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        valueLabel.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        let row = makeHStack([t, makeSpacer(), valueLabel], spacing: 8, alignment: .center)
        return padded(row, t: 5, b: 5)
    }

    private func fmtKwh(_ v: Double) -> String {
        let a = max(0, v)
        if a >= 100 { return String(format: "%.2f", a) }
        if a >= 10 { return String(format: "%.3f", a) }
        return String(format: "%.4f", a)
    }

    /// 刷新显示。
    /// - Parameters:
    ///   - electric: 最近一次电气读数（离线时保留上一次的值）
    ///   - usage: 本地持久化的用电统计
    ///   - online: 设备当前是否在线
    ///   - loaded: 是否已完成首次参数加载
    func update(electric: ElectricReading?, usage: PowerUsage, online: Bool, loaded: Bool) {
        let hasInstant = electric?.hasInstant ?? false
        let hasEnergy = electric?.energyKwh != nil
        let hasUsage = usage.hasData
        let any = hasInstant || hasEnergy || hasUsage

        if !loaded {
            sourceLabel.text = "读取中..."
            sourceLabel.textColor = C.primary
        } else if !online && !any {
            sourceLabel.text = "设备离线"
            sourceLabel.textColor = C.sub
        } else if electric == nil {
            sourceLabel.text = "未获取到数据"
            sourceLabel.textColor = C.sub
        } else if hasEnergy && usage.mode == 1 {
            sourceLabel.text = online ? "设备计量" : "设备离线 · 缓存"
            sourceLabel.textColor = online ? C.primary : C.sub
        } else if usage.mode == 2 {
            sourceLabel.text = online ? "功率估算" : "设备离线 · 缓存"
            sourceLabel.textColor = online ? C.orange : C.sub
        } else if hasInstant {
            sourceLabel.text = online ? "实时读数" : "设备离线 · 缓存"
            sourceLabel.textColor = online ? C.primary : C.sub
        } else {
            sourceLabel.text = "无电气参数"
            sourceLabel.textColor = C.sub
        }

        metricsBox.isHidden = !hasInstant
        energyBox.isHidden = !(hasEnergy || hasUsage)
        sepLine?.isHidden = !(hasInstant && (hasEnergy || hasUsage))
        emptyLabel.isHidden = any || !loaded
        noteLabel.isHidden = !any

        if loaded && !any && online {
            emptyLabel.text = "暂未读取到电压、电流等电气数据（该设备可能未提供计量功能）"
        } else if loaded && !any && !online {
            emptyLabel.text = "设备离线，且本机尚未保存该设备的用电数据"
        }

        if let v = electric?.voltage {
            vVal.text = String(format: "%.1f", v)
        } else {
            vVal.text = "--"
        }
        if let c = electric?.current {
            if c >= 100 { cVal.text = String(format: "%.1f", c) } else { cVal.text = String(format: "%.3f", c) }
        } else {
            cVal.text = "--"
        }
        if let p = electric?.effectivePowerW {
            if p >= 1000 { pVal.text = String(format: "%.0f", p) } else { pVal.text = String(format: "%.1f", p) }
        } else {
            pVal.text = "--"
        }

        let fallback = electric?.energyKwh ?? 0
        cycleVal.text = fmtKwh(hasUsage ? usage.cycleKwh : fallback) + " kWh"
        totalVal.text = fmtKwh(hasUsage ? usage.totalKwh : fallback) + " kWh"

        if !online && any {
            noteLabel.text = "设备离线：显示本机保存的最后一次用电统计，重新联网后自动继续累计。"
        } else if usage.mode == 2 {
            noteLabel.text = "功率估算：设备未上报累计电量，按实时功率估算（仅在打开本页时累计）；插座关闭后本次用电并入累计并归零，下次通电重新统计。"
        } else if usage.mode == 1 && usage.hasSession && usage.sessionStartAt > 0 {
            let df = DateFormatter()
            df.dateFormat = "MM-dd HH:mm"
            let ts = Date(timeIntervalSince1970: usage.sessionStartAt)
            if usage.lastSwitchOn == 0 {
                noteLabel.text = "本次用电：最近一次通电（\(df.string(from: ts)) 起）的用电，当前插座已关闭，再次通电后重新统计；累计用电持续累加、不清零。"
            } else {
                noteLabel.text = "本次用电：自 \(df.string(from: ts)) 起单独统计（每次重新通电后自动重新起算）；累计用电持续累加、不清零。"
            }
        } else {
            noteLabel.text = "本次用电：每次重新通电后从头统计；累计用电持续累加、不清零。"
        }
    }
}
