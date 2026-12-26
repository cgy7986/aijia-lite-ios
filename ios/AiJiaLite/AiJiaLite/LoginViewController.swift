import UIKit

final class LoginViewController: UIViewController {

    private let model: AppModel
    private let scrollView = UIScrollView()
    private let phoneField = makeField(placeholder: "手机号", keyboard: .phonePad)
    private let pwdField = makeField(placeholder: "登录密码", secure: true)
    private let codeField = makeField(placeholder: "短信验证码", keyboard: .numberPad)
    private let pwdTab = TabButton(title: "密码登录")
    private let smsTab = TabButton(title: "验证码登录")
    private let pwdBox = UIStackView()
    private let smsBox = UIStackView()
    private var mode = 0 // 0 密码登录 / 1 验证码登录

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
        phoneField.text = model.phone
    }

    // MARK: - 界面

    private func buildUI() {
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(tapBackground))
        tap.cancelsTouchesInView = false
        scrollView.addGestureRecognizer(tap)

        // 顶栏
        let brand = makeLabel("爱家", size: 22, bold: true, color: .white)
        let topBar = padded(brand, l: 18, r: 10, t: 14, b: 6)

        // 登录卡片
        pwdTab.isActive = true
        pwdTab.addTarget(self, action: #selector(tapPwdTab), for: .touchUpInside)
        smsTab.addTarget(self, action: #selector(tapSmsTab), for: .touchUpInside)
        let tabs = makeHStack([pwdTab, smsTab], spacing: 0, distribution: .fillEqually)
        tabs.heightAnchor.constraint(equalToConstant: 46).isActive = true

        let sep = UIView()
        sep.backgroundColor = C.line
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.heightAnchor.constraint(equalToConstant: 1).isActive = true

        // 密码登录区
        pwdBox.axis = .vertical
        pwdBox.spacing = 0
        pwdBox.translatesAutoresizingMaskIntoConstraints = false
        let pwdLogin = makeSolidButton("登录")
        pwdLogin.addTarget(self, action: #selector(tapPwdLogin), for: .touchUpInside)
        pwdBox.addArrangedSubview(padded(pwdField, t: 10))
        pwdBox.addArrangedSubview(padded(pwdLogin, t: 16))

        // 验证码登录区
        smsBox.axis = .vertical
        smsBox.spacing = 0
        smsBox.translatesAutoresizingMaskIntoConstraints = false
        let getCode = makeOutlineButton("获取验证码")
        getCode.setContentHuggingPriority(UILayoutPriority(999), for: .horizontal)
        getCode.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        getCode.addTarget(self, action: #selector(tapSendCode), for: .touchUpInside)
        let codeRow = makeHStack([codeField, getCode], spacing: 8, alignment: .center)
        let smsLogin = makeSolidButton("登录")
        smsLogin.addTarget(self, action: #selector(tapSmsLogin), for: .touchUpInside)
        smsBox.addArrangedSubview(padded(codeRow, t: 10))
        smsBox.addArrangedSubview(padded(smsLogin, t: 16))
        smsBox.isHidden = true

        let inner = makeVStack([padded(phoneField, t: 10), pwdBox, smsBox], spacing: 0)
        let innerBox = padded(inner, l: 16, r: 16, t: 4, b: 18)

        let card = makeVStack([tabs, sep, innerBox], spacing: 0)
        card.backgroundColor = .white
        card.layer.cornerRadius = 14
        card.clipsToBounds = true

        // 页脚
        let footer = UILabel()
        footer.numberOfLines = 0
        let ps = NSMutableParagraphStyle()
        ps.alignment = .center
        ps.lineSpacing = 3
        footer.attributedText = NSAttributedString(
            string: "免责声明：本软件为个人学习交流项目，与移动爱家官方无关；使用本软件产生的任何后果由使用者自行承担。\n原作者微信：duiin66 · 原项目：github.com/qiquhao/aijia-lite\niOS 移植版（非官方）",
            attributes: [
                .font: font(11),
                .foregroundColor: UIColor.white.withAlphaComponent(0.7),
                .paragraphStyle: ps
            ])
        footer.translatesAutoresizingMaskIntoConstraints = false
        let footBox = padded(footer, l: 24, r: 24, t: 18, b: 24)

        let content = makeVStack([topBar, padded(card, l: 16, r: 16, t: 10), footBox], spacing: 0)
        scrollView.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scrollView.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])
    }

    private func applyMode() {
        pwdTab.isActive = mode == 0
        smsTab.isActive = mode == 1
        pwdBox.isHidden = mode != 0
        smsBox.isHidden = mode != 1
    }

    // MARK: - 事件

    @objc private func tapPwdTab() {
        mode = 0
        applyMode()
    }

    @objc private func tapSmsTab() {
        mode = 1
        applyMode()
    }

    @objc private func tapPwdLogin() {
        view.endEditing(true)
        model.passwdLogin(phone: phoneField.text ?? "", pwd: pwdField.text ?? "")
    }

    @objc private func tapSendCode() {
        view.endEditing(true)
        model.smsAction(phone: phoneField.text ?? "", code: "")
    }

    @objc private func tapSmsLogin() {
        view.endEditing(true)
        model.smsAction(phone: phoneField.text ?? "", code: codeField.text ?? "")
    }

    @objc private func tapBackground() {
        view.endEditing(true)
    }
}
