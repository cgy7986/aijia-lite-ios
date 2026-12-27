import UIKit

final class DeviceDetailViewController: UIViewController {

    private let model: AppModel
    private let device: DeviceItem
    var onBack: (() -> Void)?

    private var name: String
    private var online: Bool
    private var ctrls: [ControlItem] = []
    private var infos: [KV] = []
    private var timers: [TimerTask] = []
    private var loadedParams = false
    private var electric = ElectricReading()
    private var usage = PowerUsage()

    // 界面
    private let scrollView = UIScrollView()
    private let titleButton = TapButton(type: .custom)
    private let controlsStack = UIStackView()
    private let usageCard = UsageCardView()
    private let timersStack = UIStackView()
    private var emptyTimerBox: UIView?
    private var timersBox: UIView?
    private var onlineLabel: UILabel?
    private var refreshTimer: Timer?

    // 弹窗状态
    private var activeModal: ModalView?
    private var renameField: AijiaTextField?

    private var addActionOn = true
    private var addHourField: AijiaTextField?
    private var addMinuteField: AijiaTextField?
    private var addOnBtn: UIButton?
    private var addOffBtn: UIButton?
    private var dayButtons: [UIButton] = []
    private var daySel = Set<Int>()

    private var cdField: AijiaTextField?
    private var cdActionOn = false
    private var cdOnBtn: UIButton?
    private var cdOffBtn: UIButton?

    private let dowNames = ["", "日", "一", "二", "三", "四", "五", "六"]

    init(model: AppModel, device: DeviceItem) {
        self.model = model
        self.device = device
        self.name = device.name
        self.online = device.isOnline
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 定时任务对应的开关参数名：取排序后第一个可控制项，空则 "switch_1"
    private var switchName: String {
        return ctrls.first?.name ?? "switch_1"
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = C.bg
        buildUI()
        usage = PowerUsageStore.shared.load(deviceId: device.id)
        usageCard.update(electric: nil, usage: usage, online: online, loaded: false)
        reload()
        startRefreshTimer()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startRefreshTimer()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopRefreshTimer()
    }

    deinit {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    override func willMove(toParent parent: UIViewController?) {
        super.willMove(toParent: parent)
        if parent == nil { stopRefreshTimer() }
    }

    private func startRefreshTimer() {
        guard refreshTimer == nil else { return }
        // 每 3 秒静默刷新一次，用于电压/电流/功率与功率积分统计
        refreshTimer = Timer.scheduledTimer(timeInterval: 3.0, target: self, selector: #selector(onRefreshTick), userInfo: nil, repeats: true)
    }

    private func stopRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    @objc private func onRefreshTick() {
        reload(silent: true)
    }

    // MARK: - 界面

    private func buildUI() {
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        // 顶栏：返回 / 设备名（点击弹设备信息）/ 设备信息
        let backBtn = makeIconButton(icon: 3, color: .white, size: 18, hPad: 10, vPad: 10)
        backBtn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        backBtn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        backBtn.addTarget(self, action: #selector(tapBack), for: .touchUpInside)

        titleButton.setTitle(name, for: .normal)
        titleButton.setTitleColor(.white, for: .normal)
        titleButton.titleLabel?.font = font(19, bold: true)
        titleButton.titleLabel?.lineBreakMode = .byTruncatingTail
        titleButton.titleLabel?.adjustsFontSizeToFitWidth = true
        titleButton.titleLabel?.minimumScaleFactor = 0.7
        titleButton.contentHorizontalAlignment = .center
        titleButton.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        titleButton.setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)
        titleButton.addTarget(self, action: #selector(tapInfo), for: .touchUpInside)

        let infoBtn = makeTextButton("设备信息", size: 12, color: UIColor.white.withAlphaComponent(0.8), hPad: 10, vPad: 8)
        infoBtn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        infoBtn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        infoBtn.addTarget(self, action: #selector(tapInfo), for: .touchUpInside)

        let topBar = makeHStack([backBtn, titleButton, infoBtn], spacing: 0, alignment: .center)

        // 插头图标 + 在线状态
        let heroIcon = UIView()
        heroIcon.backgroundColor = .clear
        heroIcon.translatesAutoresizingMaskIntoConstraints = false
        let plug = LineIconView(type: 2, color: .white)
        plug.translatesAutoresizingMaskIntoConstraints = false
        heroIcon.addSubview(plug)
        NSLayoutConstraint.activate([
            heroIcon.widthAnchor.constraint(equalToConstant: 56),
            heroIcon.heightAnchor.constraint(equalToConstant: 56),
            plug.widthAnchor.constraint(equalToConstant: 40),
            plug.heightAnchor.constraint(equalToConstant: 40),
            plug.centerXAnchor.constraint(equalTo: heroIcon.centerXAnchor),
            plug.centerYAnchor.constraint(equalTo: heroIcon.centerYAnchor)
        ])
        let onlineLabel = makeLabel(online ? "设备在线" : "设备离线", size: 13, color: UIColor.white.withAlphaComponent(0.9))
        onlineLabel.textAlignment = .center
        self.onlineLabel = onlineLabel
        let hero = makeVStack([heroIcon, onlineLabel], spacing: 6, alignment: .center)
        let heroBox = padded(hero, t: 10, b: 16)

        // 控制卡片容器
        controlsStack.axis = .vertical
        controlsStack.spacing = 10
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        let controlsBox = padded(controlsStack, t: 0)

        // 用电统计卡片（电压 / 电流 / 功率 / 本次与累计用电）
        let usageBox = padded(usageCard, t: 14)
        usageBox.translatesAutoresizingMaskIntoConstraints = false

        // 定时与倒计时
        let timerHeader = padded(makeLabel("定时与倒计时", size: 15, bold: true, color: .white), t: 20, b: 8)
        let addTimerBtn = makeOutlineButton("添加定时")
        addTimerBtn.addTarget(self, action: #selector(tapAddTimer), for: .touchUpInside)
        let countdownBtn = makeOutlineButton("倒计时")
        countdownBtn.addTarget(self, action: #selector(tapCountdown), for: .touchUpInside)
        let toolRow = makeHStack([addTimerBtn, countdownBtn], spacing: 10, distribution: .fillEqually)

        let emptyLabel = makeLabel("暂无定时", size: 13, color: UIColor.white.withAlphaComponent(0.8))
        let eBox = padded(emptyLabel, l: 4, t: 12, b: 0)
        eBox.isHidden = true
        emptyTimerBox = eBox

        timersStack.axis = .vertical
        timersStack.spacing = 10
        timersStack.translatesAutoresizingMaskIntoConstraints = false
        let tb = padded(timersStack, t: 10, b: 0)
        tb.isHidden = true
        timersBox = tb

        let bottomPad = UIView()
        bottomPad.backgroundColor = .clear
        bottomPad.translatesAutoresizingMaskIntoConstraints = false
        bottomPad.heightAnchor.constraint(equalToConstant: 24).isActive = true

        let content = makeVStack([topBar, heroBox, controlsBox, usageBox, timerHeader, toolRow, eBox, tb, bottomPad], spacing: 0)
        scrollView.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scrollView.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -16),
            content.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -32)
        ])
    }

    // MARK: - 数据加载

    private func reload(silent: Bool = false) {
        model.fetchDeviceParameters(deviceId: device.id, silent: silent) { [weak self] res in
            guard let self = self else { return }
            if let res = res {
                let ctrlsChanged = (res.ctrls != self.ctrls)
                let firstLoad = !self.loadedParams
                self.ctrls = res.ctrls
                self.infos = res.infos
                self.electric = res.electric
                self.loadedParams = true
                self.updateOnline(true)

                // 用电统计：按 deviceId 本地累计；本次用电按「最近一次通电」切分，累计用电持续累加
                let sw = self.currentSwitchOn()
                let hints = PowerSchedule.latestHints(timers: self.timers)
                self.usage = PowerUsageStore.shared.record(deviceId: self.device.id, electric: res.electric, switchOn: sw, hints: hints)
                self.renderUsage()

                if firstLoad || ctrlsChanged {
                    self.renderControls()
                }
                if !silent {
                    self.refreshTimers()
                }
            } else {
                self.updateOnline(false)
                PowerUsageStore.shared.markOffline(deviceId: self.device.id)
                self.renderUsage()
            }
        }
    }

    private func updateOnline(_ on: Bool) {
        online = on
        onlineLabel?.text = on ? "设备在线" : "设备离线"
    }

    /// 主开关是否处于开启状态（只看插座/开关/电源/灯光类控制项）
    private func currentSwitchOn() -> Bool? {
        let sw = ctrls.filter { AijiaAPI.isSwitchLabel($0.label) }
        if sw.isEmpty { return nil }
        return sw.contains { $0.value == "1" }
    }

    private func renderUsage() {
        usageCard.update(electric: loadedParams ? electric : nil,
                         usage: usage,
                         online: online,
                         loaded: loadedParams)
    }

    private func refreshTimers() {
        model.fetchTimers(deviceId: device.id) { [weak self] ts in
            guard let self = self, let ts = ts else { return }
            self.timers = ts
            self.renderTimers()
        }
    }

    private func clearStack(_ s: UIStackView) {
        for v in s.arrangedSubviews {
            s.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
    }

    private func renderControls() {
        clearStack(controlsStack)
        guard loadedParams else { return }
        if ctrls.isEmpty {
            let l = makeLabel("暂无可控制的开关参数", size: 13, color: UIColor.white.withAlphaComponent(0.8))
            controlsStack.addArrangedSubview(padded(l, l: 2, t: 14))
            return
        }
        for c in ctrls {
            let card = ControlCardView(item: c)
            card.onToggle = { [weak self] item in
                self?.toggleControl(item)
            }
            controlsStack.addArrangedSubview(card)
        }
    }

    private func renderTimers() {
        clearStack(timersStack)
        emptyTimerBox?.isHidden = !timers.isEmpty
        timersBox?.isHidden = timers.isEmpty
        for t in timers {
            let card = TimerCardView(task: t)
            card.onToggle = { [weak self] task in
                self?.toggleTimer(task)
            }
            card.onDelete = { [weak self] task in
                self?.askDelete(task)
            }
            timersStack.addArrangedSubview(card)
        }
    }

    // MARK: - 开关控制

    private func toggleControl(_ c: ControlItem) {
        guard let idx = ctrls.firstIndex(where: { $0.name == c.name }) else { return }
        let newOn = ctrls[idx].value != "1"
        let newVal = newOn ? "1" : "0"
        // 与安卓版一致：先乐观更新界面，再发指令
        ctrls[idx].value = newVal
        renderControls()
        let param = c.name
        model.toast("发送控制指令...")
        model.sendControl(deviceId: device.id, param: param, value: newVal) { [weak self] ok in
            guard let self = self else { return }
            if ok {
                // 云端状态回写有延迟，等 0.9s 再整体刷新
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    self.reload()
                }
            } else {
                self.reload()
            }
        }
    }

    // MARK: - 设备信息 / 重命名

    private func infoRow(_ key: String, _ value: String, valueSize: CGFloat) -> UIView {
        let k = makeLabel(key, size: 14, color: C.sub)
        k.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)

        let v = UILabel()
        v.text = value
        v.font = font(valueSize)
        v.textColor = C.text
        v.numberOfLines = 0
        v.textAlignment = .right
        v.translatesAutoresizingMaskIntoConstraints = false
        v.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        v.setContentCompressionResistancePriority(UILayoutPriority(750), for: .horizontal)

        let row = makeHStack([k, v], spacing: 8, alignment: .top)
        return padded(row, t: 6, b: 6)
    }

    @objc private func tapInfo() {
        openInfo()
    }

    private func openInfo() {
        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 0
        content.translatesAutoresizingMaskIntoConstraints = false

        if !infos.isEmpty {
            if infos.count > 6 {
                let sv = UIScrollView()
                sv.alwaysBounceVertical = true
                sv.translatesAutoresizingMaskIntoConstraints = false
                sv.heightAnchor.constraint(equalToConstant: 220).isActive = true
                let inner = UIStackView()
                inner.axis = .vertical
                inner.spacing = 0
                inner.translatesAutoresizingMaskIntoConstraints = false
                for kv in infos {
                    inner.addArrangedSubview(infoRow(kv.key, kv.value, valueSize: 14))
                }
                sv.addSubview(inner)
                NSLayoutConstraint.activate([
                    inner.topAnchor.constraint(equalTo: sv.topAnchor),
                    inner.leadingAnchor.constraint(equalTo: sv.leadingAnchor),
                    inner.trailingAnchor.constraint(equalTo: sv.trailingAnchor),
                    inner.bottomAnchor.constraint(equalTo: sv.bottomAnchor),
                    inner.widthAnchor.constraint(equalTo: sv.widthAnchor)
                ])
                content.addArrangedSubview(sv)
            } else {
                for kv in infos {
                    content.addArrangedSubview(infoRow(kv.key, kv.value, valueSize: 14))
                }
            }
        }

        content.addArrangedSubview(infoRow("设备ID", device.id, valueSize: 13))

        let sep = UIView()
        sep.backgroundColor = C.line
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
        content.addArrangedSubview(padded(sep, t: 8, b: 4))

        content.addArrangedSubview(padded(makeLabel("设备名称", size: 12, color: C.sub), t: 12, b: 6))

        let rf = makeField(placeholder: "设备名称")
        rf.text = name
        renameField = rf
        content.addArrangedSubview(rf)

        let modal = ModalView(title: "设备信息", content: content, negText: "关闭", posText: "保存名称")
        modal.setNegHandler { [weak self] in
            self?.dismissModal()
        }
        modal.setPosHandler { [weak self] in
            self?.saveRename()
        }
        showModal(modal)
    }

    private func saveRename() {
        let nm = (renameField?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        dismissModal()
        if nm.isEmpty {
            model.toast("名称不能为空")
            return
        }
        if nm == name { return }
        model.renameDevice(deviceId: device.id, newName: nm) { [weak self] ok in
            guard let self = self, ok else { return }
            self.name = nm
            self.titleButton.setTitle(nm, for: .normal)
            self.reload()
        }
    }

    // MARK: - 添加定时

    @objc private func tapAddTimer() {
        openAddTimer()
    }

    private func openAddTimer() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let hTxt = String(format: "%02d", comps.hour ?? 0)
        let mTxt = String(format: "%02d", comps.minute ?? 0)
        addActionOn = true
        daySel = []

        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 0
        content.translatesAutoresizingMaskIntoConstraints = false

        content.addArrangedSubview(makeSectionLabel("执行动作"))
        let onBtn = makeSegButton("打开")
        let offBtn = makeSegButton("关闭")
        onBtn.addTarget(self, action: #selector(tapAddOn), for: .touchUpInside)
        offBtn.addTarget(self, action: #selector(tapAddOff), for: .touchUpInside)
        addOnBtn = onBtn
        addOffBtn = offBtn
        refreshAddSeg()
        content.addArrangedSubview(makeHStack([onBtn, offBtn], spacing: 8, distribution: .fillEqually))

        content.addArrangedSubview(makeSectionLabel("时间"))
        let hf = makeNumField(placeholder: "时")
        hf.text = hTxt
        hf.addTarget(self, action: #selector(numChanged(_:)), for: .editingChanged)
        let mf = makeNumField(placeholder: "分")
        mf.text = mTxt
        mf.addTarget(self, action: #selector(numChanged(_:)), for: .editingChanged)
        addHourField = hf
        addMinuteField = mf
        let colon = makeLabel(":", size: 20, color: C.text)
        let timeRow = makeHStack([hf, padded(colon, l: 10, r: 10), mf], spacing: 0, alignment: .center)
        hf.widthAnchor.constraint(equalTo: mf.widthAnchor).isActive = true
        content.addArrangedSubview(timeRow)

        content.addArrangedSubview(makeSectionLabel("重复（不选则仅执行一次）"))
        var dayBtns: [UIButton] = []
        for i in 1...7 {
            let b = makeDayButton(dowNames[i], selected: false)
            b.tag = i
            b.addTarget(self, action: #selector(tapDay(_:)), for: .touchUpInside)
            dayBtns.append(b)
        }
        dayButtons = dayBtns
        content.addArrangedSubview(makeHStack(dayBtns, spacing: 4, distribution: .fillEqually))

        let modal = ModalView(title: "添加定时", content: content, negText: "取消", posText: "保存")
        modal.setNegHandler { [weak self] in
            self?.dismissModal()
        }
        modal.setPosHandler { [weak self] in
            self?.submitAddTimer()
        }
        showModal(modal)
    }

    private func makeDayButton(_ title: String, selected: Bool) -> TapButton {
        let b = TapButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.contentEdgeInsets = UIEdgeInsets(top: 8, left: 2, bottom: 8, right: 2)
        b.layer.cornerRadius = 8
        b.translatesAutoresizingMaskIntoConstraints = false
        styleDayButton(b, selected: selected)
        return b
    }

    private func styleDayButton(_ b: UIButton, selected: Bool) {
        b.backgroundColor = selected ? C.primary : .white
        b.setTitleColor(selected ? .white : C.text, for: .normal)
        b.titleLabel?.font = font(14, bold: selected)
        b.layer.borderWidth = selected ? 0 : 1
        b.layer.borderColor = C.line.cgColor
    }

    private func refreshAddSeg() {
        if let on = addOnBtn { styleSegButton(on, active: addActionOn) }
        if let off = addOffBtn { styleSegButton(off, active: !addActionOn) }
    }

    @objc private func tapAddOn() {
        addActionOn = true
        refreshAddSeg()
    }

    @objc private func tapAddOff() {
        addActionOn = false
        refreshAddSeg()
    }

    @objc private func tapDay(_ sender: UIButton) {
        let d = sender.tag
        if daySel.contains(d) {
            daySel.remove(d)
        } else {
            daySel.insert(d)
        }
        for b in dayButtons {
            styleDayButton(b, selected: daySel.contains(b.tag))
        }
    }

    @objc private func numChanged(_ sender: UITextField) {
        clampDigits(sender)
    }

    /// 对应安卓 showAddTimerDialog 的保存逻辑
    private func submitAddTimer() {
        let hs = (addHourField?.text ?? "").trimmingCharacters(in: .whitespaces)
        let ms = (addMinuteField?.text ?? "").trimmingCharacters(in: .whitespaces)
        dismissModal()
        guard let hh = Int(hs), let mm = Int(ms) else {
            model.toast("时间格式不正确")
            return
        }
        guard hh >= 0, hh <= 23, mm >= 0, mm <= 59 else {
            model.toast("时间超出范围")
            return
        }

        let days = daySel.sorted()
        let schedule: String
        if days.isEmpty {
            // 单次：今天该时刻若已过则顺延到明天
            let cal = Calendar.current
            let now = Date()
            var comps = cal.dateComponents([.year, .month, .day], from: now)
            comps.hour = hh
            comps.minute = mm
            comps.second = 0
            var target = cal.date(from: comps) ?? now
            if target <= now {
                target = cal.date(byAdding: .day, value: 1, to: target) ?? target
            }
            let tc = cal.dateComponents([.year, .month, .day], from: target)
            schedule = "0 \(mm) \(hh) \(tc.day ?? 1) \(tc.month ?? 1) ? \(tc.year ?? 2026)"
        } else {
            let dow = days.map { String($0) }.joined(separator: ",")
            schedule = "0 \(mm) \(hh) ? * \(dow)"
        }

        let sw = switchName
        let value = addActionOn ? "1" : "0"
        model.createTimer(deviceId: device.id, switchName: sw, scheduleType: 1, schedule: schedule, value: value) { [weak self] in
            self?.refreshTimers()
        }
    }

    // MARK: - 倒计时

    @objc private func tapCountdown() {
        openCountdown()
    }

    private func openCountdown() {
        cdActionOn = false
        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 0
        content.translatesAutoresizingMaskIntoConstraints = false

        content.addArrangedSubview(makeSectionLabel("分钟"))
        let f = makeField(placeholder: "分钟数", keyboard: .numberPad)
        f.text = "5"
        cdField = f
        content.addArrangedSubview(f)

        var quick: [UIView] = []
        for v in [5, 15, 30, 60] {
            let b = makeOutlineButton("\(v) 分钟", fontSize: 13, hPad: 4, vPad: 8)
            b.tag = v
            b.addTarget(self, action: #selector(tapQuick(_:)), for: .touchUpInside)
            quick.append(b)
        }
        content.addArrangedSubview(padded(makeHStack(quick, spacing: 6, distribution: .fillEqually), t: 10))

        content.addArrangedSubview(makeSectionLabel("倒计时结束后"))
        let onBtn = makeSegButton("打开设备")
        let offBtn = makeSegButton("关闭设备")
        onBtn.addTarget(self, action: #selector(tapCdOn), for: .touchUpInside)
        offBtn.addTarget(self, action: #selector(tapCdOff), for: .touchUpInside)
        cdOnBtn = onBtn
        cdOffBtn = offBtn
        refreshCdSeg()
        content.addArrangedSubview(makeHStack([onBtn, offBtn], spacing: 8, distribution: .fillEqually))

        let modal = ModalView(title: "倒计时", content: content, negText: "取消", posText: "开始")
        modal.setNegHandler { [weak self] in
            self?.dismissModal()
        }
        modal.setPosHandler { [weak self] in
            self?.submitCountdown()
        }
        showModal(modal)
    }

    private func refreshCdSeg() {
        if let on = cdOnBtn { styleSegButton(on, active: cdActionOn) }
        if let off = cdOffBtn { styleSegButton(off, active: !cdActionOn) }
    }

    @objc private func tapCdOn() {
        cdActionOn = true
        refreshCdSeg()
    }

    @objc private func tapCdOff() {
        cdActionOn = false
        refreshCdSeg()
    }

    @objc private func tapQuick(_ sender: UIButton) {
        cdField?.text = String(sender.tag)
    }

    /// 对应安卓 showCountdownDialog 的保存逻辑
    private func submitCountdown() {
        var mins = Int((cdField?.text ?? "").trimmingCharacters(in: .whitespaces)) ?? 5
        dismissModal()
        if mins <= 0 { mins = 1 }
        let target = Date().addingTimeInterval(Double(mins) * 60)
        let c = Calendar.current.dateComponents([.second, .minute, .hour, .day, .month, .year], from: target)
        let schedule = "\(c.second ?? 0) \(c.minute ?? 0) \(c.hour ?? 0) \(c.day ?? 1) \(c.month ?? 1) ? \(c.year ?? 2026)"
        let sw = switchName
        let value = cdActionOn ? "1" : "0"
        model.createTimer(deviceId: device.id, switchName: sw, scheduleType: 2, schedule: schedule, value: value) { [weak self] in
            self?.refreshTimers()
        }
    }

    // MARK: - 启用 / 停用 / 删除定时

    private func toggleTimer(_ t: TimerTask) {
        let st = t.enabled ? 2 : 1
        model.updateTimerStatus(task: t, status: st) { [weak self] in
            self?.refreshTimers()
        }
    }

    private func askDelete(_ t: TimerTask) {
        let l = makeLabel("确定删除这条定时任务吗？", size: 14, color: C.text)
        l.numberOfLines = 0
        let content = makeVStack([padded(l, t: 4)], spacing: 0)
        let modal = ModalView(title: "删除定时", content: content, negText: "取消", posText: "删除")
        modal.setNegHandler { [weak self] in
            self?.dismissModal()
        }
        modal.setPosHandler { [weak self] in
            guard let self = self else { return }
            self.dismissModal()
            let tid = t.id
            self.model.deleteTimer(taskId: tid) { [weak self] in
                self?.refreshTimers()
            }
        }
        showModal(modal)
    }

    // MARK: - 弹窗控制

    private func showModal(_ modal: ModalView) {
        activeModal?.removeFromSuperview()
        activeModal = modal
        view.endEditing(true)
        view.addSubview(modal)
        NSLayoutConstraint.activate([
            modal.topAnchor.constraint(equalTo: view.topAnchor),
            modal.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            modal.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            modal.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        modal.alpha = 0
        UIView.animate(withDuration: 0.15) {
            modal.alpha = 1
        }
    }

    private func dismissModal() {
        view.endEditing(true)
        activeModal?.removeFromSuperview()
        activeModal = nil
    }

    // MARK: - 返回

    @objc private func tapBack() {
        stopRefreshTimer()
        onBack?()
    }
}
