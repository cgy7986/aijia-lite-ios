import UIKit

final class DeviceListViewController: UIViewController {

    private let model: AppModel
    var onSelect: ((DeviceItem) -> Void)?

    private let scrollView = UIScrollView()
    private let devicesStack = UIStackView()
    private var emptyBox: UIView?
    private var listBox: UIView?
    private var emptyLabel: UILabel?
    private var filterBtn: TapButton?
    private var onlySocketSwitch = false

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = C.bg
        buildUI()
        model.onDevicesChanged = { [weak self] in
            self?.reload()
        }
        reload()
    }

    override func willMove(toParent parent: UIViewController?) {
        super.willMove(toParent: parent)
        if parent == nil {
            model.onDevicesChanged = nil
        }
    }

    // MARK: - 界面

    private func buildUI() {
        // 顶栏：爱家 + 退出
        let title = makeLabel("爱家", size: 22, bold: true, color: .white)
        let logoutBtn = makeTextButton("退出", size: 14, color: UIColor.white.withAlphaComponent(0.8), hPad: 10, vPad: 8)
        logoutBtn.addTarget(self, action: #selector(tapLogout), for: .touchUpInside)
        let header = makeHStack([title, makeSpacer(), logoutBtn], spacing: 0, alignment: .center)
        let headerBox = padded(header, l: 18, r: 10, t: 14, b: 6)
        view.addSubview(headerBox)
        NSLayoutConstraint.activate([
            headerBox.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerBox.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerBox.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: headerBox.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        // 我的设备 + 筛选（全部/仅插座开关） + 刷新
        let myLabel = makeLabel("我的设备", size: 15, bold: true, color: .white)
        let fBtn = makeTextButton("全部设备", size: 12, color: UIColor.white.withAlphaComponent(0.9), hPad: 8, vPad: 8)
        fBtn.addTarget(self, action: #selector(tapFilter), for: .touchUpInside)
        filterBtn = fBtn
        styleFilterButton(fBtn)
        let refreshBtn = makeTextButton("刷新", size: 13, color: UIColor.white.withAlphaComponent(0.9), hPad: 8, vPad: 8)
        refreshBtn.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        refreshBtn.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        refreshBtn.addTarget(self, action: #selector(tapRefresh), for: .touchUpInside)
        let row = makeHStack([myLabel, makeSpacer(), fBtn, refreshBtn], spacing: 2, alignment: .center)
        let rowBox = padded(row, l: 16, r: 10, t: 8)

        // 空态
        let empty = makeLabel("暂无设备", size: 14, color: UIColor.white.withAlphaComponent(0.8))
        empty.numberOfLines = 0
        emptyLabel = empty
        let eBox = padded(empty, l: 20, r: 16, t: 18, b: 24)
        eBox.isHidden = true
        emptyBox = eBox

        // 设备卡片容器
        devicesStack.axis = .vertical
        devicesStack.spacing = 10
        devicesStack.translatesAutoresizingMaskIntoConstraints = false
        let lBox = padded(devicesStack, l: 16, r: 16, t: 10, b: 24)
        listBox = lBox

        let content = makeVStack([rowBox, eBox, lBox], spacing: 0)
        scrollView.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scrollView.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])
    }

    // MARK: - 数据刷新

    private func reload() {
        for v in devicesStack.arrangedSubviews {
            devicesStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        let all = model.devices
        let ds = onlySocketSwitch ? all.filter { $0.isSocketOrSwitch } : all
        emptyBox?.isHidden = !ds.isEmpty
        listBox?.isHidden = ds.isEmpty
        if all.isEmpty {
            emptyLabel?.text = "暂无设备"
        } else if ds.isEmpty {
            emptyLabel?.text = "未找到插座或开关设备，可点右上角切换回「全部设备」"
        }
        for d in ds {
            let card = DeviceCardView(device: d)
            card.addTarget(self, action: #selector(tapDevice(_:)), for: .touchUpInside)
            devicesStack.addArrangedSubview(card)
        }
    }

    private func styleFilterButton(_ b: UIButton) {
        let active = onlySocketSwitch
        b.setTitle(active ? "仅插座/开关" : "全部设备", for: .normal)
        b.setTitleColor(active ? .white : UIColor.white.withAlphaComponent(0.85), for: .normal)
        b.titleLabel?.font = font(12, bold: active)
        b.backgroundColor = active ? UIColor.white.withAlphaComponent(0.28) : .clear
        b.layer.cornerRadius = 8
    }

    // MARK: - 事件

    @objc private func tapFilter() {
        onlySocketSwitch = !onlySocketSwitch
        if let b = filterBtn { styleFilterButton(b) }
        reload()
    }

    @objc private func tapRefresh() {
        model.refreshDevices()
    }

    @objc private func tapLogout() {
        model.logout()
    }

    @objc private func tapDevice(_ sender: UIControl) {
        guard let card = sender as? DeviceCardView else { return }
        onSelect?(card.device)
    }
}

/// 设备列表里的单个设备卡片（对应原 SwiftUI deviceRow）
final class DeviceCardView: UIControl {

    let device: DeviceItem

    init(device: DeviceItem) {
        self.device = device
        super.init(frame: .zero)
        backgroundColor = .white
        layer.cornerRadius = 14
        translatesAutoresizingMaskIntoConstraints = false

        let icon = IconCircleView(iconType: 2, iconColor: C.primary, bgColor: C.iconBlueBg)

        // 允许两行完整显示名称，避免被截断成只剩第一个字
        let name = makeLabel(device.name, size: 17, bold: true, color: C.text)
        name.numberOfLines = 2
        name.lineBreakMode = .byCharWrapping
        name.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        name.setContentCompressionResistancePriority(UILayoutPriority(999), for: .vertical)
        name.setContentHuggingPriority(UILayoutPriority(251), for: .horizontal)
        let status = makeLabel(device.isOnline ? "设备在线" : "设备离线", size: 12, color: device.isOnline ? C.green : C.sub)
        status.setContentCompressionResistancePriority(UILayoutPriority(900), for: .horizontal)
        let texts = makeVStack([name, status], spacing: 2)

        let chevron = LineIconView(type: 4, color: C.chevron)
        chevron.translatesAutoresizingMaskIntoConstraints = false

        addSubview(icon)
        addSubview(texts)
        addSubview(chevron)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            icon.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            icon.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.62 : 1.0 }
    }
}
