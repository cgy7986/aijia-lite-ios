# 爱家Lite iOS（最低 iOS 13.0）

对开源项目 [qiquhao/aijia-lite](https://github.com/qiquhao/aijia-lite)（安卓版「爱家 Lite」，移动爱家/AndLink 智能插座精简客户端）的 iOS 移植版。
本版**最低部署目标为 iOS 13.0**，仅保留智能插座核心功能，Bundle ID 独立，可与官方「移动爱家」共存。

## 实现方式：UIKit

为兼容 iOS 13 并保持界面与旧设备一致，界面层使用 UIKit（不依赖 SwiftUI / Swift Concurrency）：

| 项目 | 首版（iOS 15.4.1） | 本版（iOS 13.0） |
|---|---|---|
| 界面框架 | SwiftUI（`App`/`View`/`@StateObject`/`.task`） | UIKit（`UIViewController` + `UIStackView` + Auto Layout） |
| 并发 / 网络 | `async/await`、`URLSession.data(for:)` | `URLSession.dataTask` 回调 + `DispatchQueue.main` |
| 图标 | SwiftUI `Canvas` 绘制 | `UIBezierPath` / `draw(_:)` 自绘（无 SF Symbols 依赖） |
| 应用入口 | `@main struct App` | `@UIApplicationMain class AppDelegate` |
| 启动屏 | `UILaunchScreen`（iOS 14+） | `LaunchScreen.storyboard`（同时保留 `UILaunchScreen`） |
| 状态栏 | 深色模式 | `preferredStatusBarStyle = .lightContent` |
| 安全区布局 | — | `safeAreaLayoutGuide` + `contentInsetAdjustmentBehavior = .never` |

接口、加密、参数识别、cron 规则与安卓原版 1:1 保持一致，仅调用方式改为回调式。

> **短信验证码登录修复（1.2.1）**：安卓原版 `aesHex()` 的密钥写成 `"CMc c hY1343CLKEBZ"`（18 字节、含 2 个空格、大小写混杂），不是合法 AES 密钥，导致原版与首版 iOS 都无法发送验证码。经对官方 10.13.0 客户端字符串池核对，真实密钥为 16 字节大写 **`CMCCHY1343CLKEBZ`**；`AES/ECB/PKCS5Padding` + 大写 hex 对 `/login/user/uniAuth/sendSmsCode` 实测返回 `code=1000000`（成功）。iOS 版已改用该密钥，`sendSmsCode` 与 `smsCodeLogin` 共用同一 `phoneNumber` 密文格式。

## 功能范围（与安卓原版对齐）

- 账号登录：密码登录（`sha1("fetion.com.cn:" + pwd)` + `md5(pwd)`）、短信验证码登录
- 设备列表：在线 / 离线状态、刷新、退出登录
- 开关控制：`switch* / power* / outlet* / relay* / onoff* / plug*` 及值为 `0/1` 的参数，多路开关
- 童锁：`child_lock` / `childlock`，锁定 / 解锁
- 定时任务：查看、添加（时/分、星期重复、打开/关闭）、启用 / 停用、删除
- 倒计时：N 分钟后打开或关闭（seconds cron 触发）
- 设备信息：固件 / 软件版本等只读参数 + 设备 ID，支持重命名

### 与原 Android 版的对应关系

| 功能 | 接口 | 位置 |
|---|---|---|
| 密码登录 | `POST /base/user/passwdLogin` | `AppModel.passwdLogin` |
| 发送验证码 | `POST /login/user/uniAuth/sendSmsCode` | `AppModel.smsAction` |
| 验证码登录 | `POST /login/user/uniAuth/smsCodeLogin` | `AppModel.smsAction` |
| 换取平台凭证 | `GET /espapi/cloud/json/loginByApp`（API_KEY 环境 11/20/0/1/10/2 轮询） | `AppModel.fetchApiKey` |
| 设备列表 | `GET /espapi/v3/cloud/json/family/devices/list?...` | `AppModel.loadDevices` |
| 设备参数 | `GET /espapi/v3/cloud/json/family/devices/parameters/get?deviceId=` | `AppModel.fetchDeviceParameters` |
| 开关控制 | `PUT /espapi/cloud/json/devices/{id}/parameters` | `AppModel.sendControl` |
| 重命名 | `PUT /espapi/cloud/json/devices/{id}` | `AppModel.renameDevice` |
| 定时列表 | `GET /espapi/cloud/json/timeTask?deviceId=` | `AppModel.fetchTimers` |
| 新建定时/倒计时 | `POST /espapi/cloud/json/timeTask` | `AppModel.createTimer` |
| 启停定时 | `PUT /espapi/cloud/json/timeTask/{id}` | `AppModel.updateTimerStatus` |
| 删除定时 | `DELETE /espapi/cloud/json/timeTask/{id}` | `AppModel.deleteTimer` |

cron 格式与原版一致：`0 mm HH ? * 1,2,...,7`（周日为 1，周六为 7）；倒计时为 `ss mm HH dd MM ? yyyy` 且 `scheduleType=2`。

## 工程结构

```
ios/AiJiaLite/
├── project.yml                  # XcodeGen 工程定义（Bundle ID com.lcs.aijialite，最低 iOS 13.0）
├── ci_build.sh                  # 构建脚本（CI 与本地共用，单一 iOS 13.0 路径）
├── build_ipa.sh                 # macOS 本地一键出包（调用 ci_build.sh）
└── AiJiaLite/
    ├── AppDelegate.swift        # @UIApplicationMain
    ├── RootViewController.swift # 根容器：登录页 / 设备列表 / 设备详情切换 + Toast
    ├── LoginViewController.swift
    ├── DeviceListViewController.swift     # 含 DeviceCardView
    ├── DeviceDetailViewController.swift   # 开关、定时、倒计时、设备信息弹窗
    ├── Cards.swift              # ControlCardView / TimerCardView
    ├── Components.swift         # 输入框、按钮、布局辅助
    ├── ModalView.swift          # 通用居中弹窗（含键盘避让）
    ├── Icons.swift              # LineIconView / IconCircleView（UIBezierPath 绘制）
    ├── AppModel.swift           # 业务逻辑与接口调用（回调式）
    ├── AijiaAPI.swift           # 网络、MD5/SHA1/AES(CommonCrypto)、Cookie、参数/cron 规则
    ├── Models.swift             # DeviceItem / ControlItem / KV / TimerTask
    ├── Theme.swift              # 颜色常量（与安卓版 C_* 对应）
    ├── Info.plist
    ├── LaunchScreen.storyboard
    └── Assets.xcassets          # AppIcon / AccentColor / LaunchBg
```

## 构建方式

### 方案 A：GitHub Actions 云端构建（无需 Mac）

1. 把本目录内容（`ios/`、`.github/`、`README_iOS.md`）推到 GitHub 仓库
2. Actions → **Build iOS IPA** → Run workflow（push `ios/**` 或 `.github/**` 也会自动触发）
3. 完成后下载 Artifacts：
   - `AiJiaLite-unsigned-ipa` → 解压得到 `AiJiaLite-unsigned.ipa`
   - `build-log` → 含 `build.log`（编译日志，失败时用于定位）

**CI 构建策略（`ci_build.sh`）**：直接以 `IPHONEOS_DEPLOYMENT_TARGET=13.0`、`-sdk iphoneos`、`CODE_SIGNING_ALLOWED=NO` 编译并打包未签名 IPA；脚本用 `vtool -show` 与 `PlistBuddy` 复核构建产物版本，保证不低于 iOS 13.0。

### 方案 B：macOS 本地构建

```bash
brew install xcodegen
bash ios/AiJiaLite/build_ipa.sh
# 产物：ios/AiJiaLite/AiJiaLite-unsigned.ipa
```

## 安装到 iOS 13 设备

- **Apple ID 自签**：用 Sideloadly / 爱思助手把未签名 IPA 签入设备（免费账号 7 天需重签一次）。
- **越狱设备**：通过 Filza / 终端把 IPA 解压出的 `Payload/AiJiaLite.app` 放入 `/Applications/` 并 `uicache`（需要 AppSync 或越狱环境支持）。
- **TrollStore 不适用于 iOS 13**（TrollStore 要求 iOS 14.0–16.6.1 或 17.0），本版请走上面两种方式；在更高版本系统上可按 TrollStore 方式安装。
- 新版 iOS（iOS 14 及以上）同样可以安装本包，部署目标降低不影响新系统。

### 设备与架构

- 本工程只产出 **arm64**：iOS 13 支持的机型全部为 arm64（iPhone 6s / SE 第一代 / 6s Plus / 7 / 7 Plus / 8 / X / XS / XR 及之后所有机型）。
- iOS 13 已内置 Swift 运行时（iOS 12.2+ 起系统自带），无需在包内嵌入 Swift 标准库。

## 与官方版共存

- Bundle ID：`com.lcs.aijialite`（官方「移动爱家」为不同 Bundle ID）
- 显示名：「爱家Lite」
- 可同时安装，互不覆盖；两者登录同一账号互不影响。

## 已知限制与风险（如实说明）

1. **已在云端编译通过**：本机为 Windows（无 Xcode），工程已通过 GitHub Actions 的 Xcode 16.4 / iPhoneOS 18.5 SDK 编译并产出未签名 IPA，产物 `MinimumOSVersion=13.0`、`LC_BUILD_VERSION minos=13.0.0`、arm64；未签名包需按下文自签后才能安装。
2. **短信验证码登录已修复**：安卓原版 `aesHex()` 密钥 `"CMc c hY1343CLKEBZ"` 为 18 字节（含空格、大小写混杂），原版执行即抛 `InvalidKeyException`。本版改用官方真实密钥 `CMCCHY1343CLKEBZ`（16 字节，AES/ECB/PKCS5Padding，大写 hex 输出），已对 `sendSmsCode` 实测返回 `1000000 成功`；验证码错误时接口返回 `104215 短信验证码错误或已失效`。密码登录不受影响。
3. 未对「验证码登录成功 → 换取 API key」整条链路做真机实测（需真实短信验证码）；代码沿用原版 `JSESSIONID` + `data.passId` + `fetchApiKey` 流程，如返回结构与预期不符请反馈。
4. **未在真机验证**：登录、设备读取、控制下发、定时任务等行为逻辑与安卓原版接口一致，但实际云端返回与设备固件差异需在真机上实测。
5. 接口来自对官方 App 的抓包与反编译，官方更新后可能失效；仅限个人学习自用，请勿用于商业或非法用途。

## 推送到 GitHub

已推送至个人仓库：https://github.com/cgy7986/aijia-lite-ios （`main` 分支：`ios/`、`.github/`、`README_iOS.md`）。

云端构建已通过（GitHub Actions、macos-15-intel、Xcode 16.4、iPhoneOS 18.5 SDK）。最新 **1.2.1 (build 4)** 产物校验（Commit `9122e42`，对应工作流运行 `51892387823`）：
`CFBundleIdentifier=com.lcs.aijialite`、`CFBundleDisplayName=爱家Lite`、`CFBundleShortVersionString=1.2.1`、`CFBundleVersion=4`、`MinimumOSVersion=13.0`、Mach-O `LC_BUILD_VERSION minos=13.0.0`、`arm64`；二进制内已包含新密钥字符串 `CMCCHY1343CLKEBZ` 且不再包含旧的非法 18 字节串；IPA 大小 233,782 字节，`SHA256=7722b183798e8f07db62caf1013f34696bd0a2d95f16311e588f41057f04afac`。

> 1.2.0 版因原版短信加密密钥长度为 18 字节，点击「获取验证码」必然报错；1.2.1 改用官方真实密钥 `CMCCHY1343CLKEBZ` 后修复。

如需推送其他仓库：

```bash
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

## 署名与免责

- 原安卓作者微信：`duiin66`，原项目：https://github.com/qiquhao/aijia-lite
- 本 iOS 移植版为非官方个人学习项目，与移动爱家官方无关；使用本软件产生的任何后果由使用者自行承担。
