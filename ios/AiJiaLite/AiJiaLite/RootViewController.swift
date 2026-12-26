import UIKit

final class RootViewController: UIViewController {

    private let model = AppModel.shared
    private var current: UIViewController?

    private let toastContainer = UIView()
    private let toastLabel = UILabel()
    private var toastToken = 0

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = C.bg
        setupToast()

        model.onToast = { [weak self] text in
            self?.showToast(text)
        }
        model.onAuthChanged = { [weak self] in
            self?.syncRoot()
        }

        if model.apiKey.isEmpty {
            showLogin()
        } else {
            showList()
            model.refreshDevices()
        }
    }

    // MARK: - 根页面切换

    /// 登录态变化时同步根页面（与原 SwiftUI RootView 的 if apiKey.isEmpty 等价）
    private func syncRoot() {
        let logged = !model.apiKey.isEmpty
        if logged {
            if !(current is DeviceListViewController) && !(current is DeviceDetailViewController) {
                showList()
            }
        } else {
            if !(current is LoginViewController) {
                showLogin()
            }
        }
    }

    private func setChild(_ vc: UIViewController) {
        if let old = current {
            old.willMove(toParent: nil)
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        addChild(vc)
        vc.view.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(vc.view, belowSubview: toastContainer)
        NSLayoutConstraint.activate([
            vc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            vc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            vc.view.topAnchor.constraint(equalTo: view.topAnchor),
            vc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        vc.didMove(toParent: self)
        current = vc
        setNeedsStatusBarAppearanceUpdate()
    }

    private func showLogin() {
        setChild(LoginViewController(model: model))
    }

    private func showList() {
        let vc = DeviceListViewController(model: model)
        vc.onSelect = { [weak self] device in
            self?.showDetail(device)
        }
        setChild(vc)
    }

    private func showDetail(_ device: DeviceItem) {
        let vc = DeviceDetailViewController(model: model, device: device)
        vc.onBack = { [weak self] in
            self?.showList()
        }
        setChild(vc)
    }

    // MARK: - 底部轻提示（对应安卓 toast）

    private func setupToast() {
        toastContainer.backgroundColor = C.toastBg
        toastContainer.layer.cornerRadius = 18
        toastContainer.isHidden = true
        toastContainer.isUserInteractionEnabled = false
        toastContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toastContainer)

        toastLabel.font = font(13)
        toastLabel.textColor = .white
        toastLabel.textAlignment = .center
        toastLabel.numberOfLines = 0
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastContainer.addSubview(toastLabel)

        NSLayoutConstraint.activate([
            toastContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -48),
            toastContainer.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            toastContainer.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),
            toastLabel.topAnchor.constraint(equalTo: toastContainer.topAnchor, constant: 9),
            toastLabel.bottomAnchor.constraint(equalTo: toastContainer.bottomAnchor, constant: -9),
            toastLabel.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 16),
            toastLabel.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -16)
        ])
    }

    private func showToast(_ text: String) {
        guard !text.isEmpty else { return }
        toastToken += 1
        let token = toastToken
        toastLabel.text = text
        toastContainer.isHidden = false
        toastContainer.alpha = 1.0
        view.bringSubviewToFront(toastContainer)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard let self = self, self.toastToken == token else { return }
            self.toastContainer.isHidden = true
        }
    }
}
