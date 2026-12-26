# 爱家Lite iOS（最低 iOS 10.0）

对开源项目 [qiquhao/aijia-lite](https://github.com/qiquhao/aijia-lite)（安卓版「爱家 Lite」，移动爱家/AndLink 智能插座精简客户端）的 iOS 移植版。
本版**最低部署目标为 iOS 10.0**，仅保留智能插座核心功能，Bundle ID 独立，可与官方「移动爱家」共存。

## 为什么重写为 UIKit

iOS 10 不支持 SwiftUI（SwiftUI 需要 iOS 13+），因此：

| 项目 | 旧版（iOS 15.4.1） | 本版（iOS 10.0） |
|---|---|---|
| 界面框架 | SwiftUI（`App`/`View`/`@StateObject`/`.task`） | UIKit（`UIViewController` + `UIStackView` + Auto Layout） |
| 并发 / 网络 | `async/await`、`URLSession.data(for:)` | `URLSession.dataTask` 回调 + `DispatchQueue.main` |
| 图标 | SwiftUI `Canvas` 绘制 | `UIBezierPath` / `draw(_:)` 自绘（无 SF Symbols 依赖） |
| 应用入口 | `@main struct App` | `@UIApplicationMain class AppDelegate` |
| 启动屏 | `UILaunchScreen`（iOS 14+） | `LaunchScreen.storyboard`（同时保留 `UILaunchScreen`） |
| 状态栏 | 深色模式 | `preferredStatusBarStyle = .lightContent` |

接口、加密、参数识别、cron 规则与安卓原版 1:1 保持一致，仅调用方式改为回调式。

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
├── project.yml                  # XcodeGen 工程定义（Bundle ID com.lcs.aijialite，最低 iOS 10.0）
├── ci_build.sh                  # 构建脚本（CI 与本地共用，含 10.0 失败时的回退逻辑）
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

1. 把本目录内容（`ios/`、`.github/`、`README_iOS.md`）推到 GitHub 仓库（见下方「推送到 GitHub」）
2. Actions → **Build iOS IPA** → Run workflow
3. 完成后下载 Artifacts：
   - `AiJiaLite-unsigned-ipa` → 解压得到 `AiJiaLite-unsigned.ipa`
   - `build-log` → 含 `build.log` 与 `build_mode.txt`（查看走了哪条构建路径）

**CI 构建策略（`ci_build.sh`）**：现代 Xcode（15/16）对低于其支持下限的部署目标可能报错，因此脚本分两步：

1. 先以 `IPHONEOS_DEPLOYMENT_TARGET=10.0` 直接编译；
2. 若失败，则回退为 `12.0` 编译，再用 `vtool -arch arm64 -set-build-version 2 10.0 18.0 -replace` 将该 Mach-O 的 `LC_BUILD_VERSION` `minos` 改回 `10.0`，并把 `Info.plist` 的 `MinimumOSVersion` 设为 `10.0`。
3. `build_mode.txt` 记录实际路径（`10.0` 或 `patched-12.0-to-10.0`）。

### 方案 B：macOS 本地构建

```bash
brew install xcodegen
bash ios/AiJiaLite/build_ipa.sh
# 产物：ios/AiJiaLite/AiJiaLite-unsigned.ipa
```

## 安装到 iOS 10 设备

- **Apple ID 自签**：用 Sideloadly / 爱思助手把未签名 IPA 签入设备（免费账号 7 天需重签一次）。
- **越狱设备**：通过 Filza / 终端把 IPA 解压出的 `Payload/AiJiaLite.app` 放入 `/Applications/` 并 `uicache`（需要 AppSync 或越狱环境支持）。
- **TrollStore 不适用于 iOS 10**（TrollStore 要求 iOS 14.0–16.6.1 / 17.0），本版请走上面两种方式。
- 旧版本（iOS 15.4.1 以上）同样可以安装本包，部署目标降低不影响新系统。

### 设备与架构限制

- 本工程只产出 **arm64**（Xcode 14 起已移除 armv7 支持）。因此可运行的 iOS 10 设备为 **iPhone 5s / 6 / 6s / 7 / SE（第一代）** 等 64 位机型；**iPhone 5 / 5c（armv7，最高 iOS 10.3.4）无法安装**，需要 Xcode 13 及更早工具链另行构建。
- iOS 10 没有系统内置 Swift 运行时，本工程设置 `ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES=YES`，Swift 标准库会随包嵌入 `Frameworks/`。

## 与官方版共存

- Bundle ID：`com.lcs.aijialite`（官方「移动爱家」为不同 Bundle ID）
- 显示名：「爱家Lite」
- 可同时安装，互不覆盖；两者登录同一账号互不影响。

## 已知限制与风险（如实说明）

1. **未在本机真实编译**：开发环境为 Windows，无 Xcode。已完成 tree-sitter-swift 语法树检查（13 个 Swift 文件 0 语法错误）、YAML / plist / storyboard XML / shell 语法检查、`#selector` 与 `@objc` 方法逐一比对、iOS 11+ API 静态扫描。最终结果以 GitHub Actions 的 `build-log` 为准；若报错把 `build-log` 内容发回即可修复。
2. **短信验证码登录在原版密钥下不可用**：安卓原版 `aesHex()` 的密钥字符串 `"CMc c hY1343CLKEBZ"` 实际为 18 字节，不是合法 AES 长度（需 16/24/32）。本移植保持原接口和原密钥，但会抛出可读错误「短信加密密钥长度为 18 字节……」，**密码登录不受影响**。
3. **iOS 10 运行时兼容性存在不确定性**：若 Xcode 拒绝直接以 10.0 编译，回退路径是用 12.0 编译后把 `minos` 改为 10.0。已确保代码中没有直接调用 iOS 11+ API（未使用 `safeAreaLayoutGuide`、`contentLayoutGuide`、SF Symbols、Swift Concurrency 等），但 Swift 运行时与系统库在 iOS 10 上的实际加载情况取决于 Xcode 工具链，无法在 Windows 上验证；请以真机启动实测为准。
4. 接口来自对官方 App 的抓包与反编译，官方更新后可能失效；仅限个人学习自用，请勿用于商业或非法用途。

## 推送到 GitHub

本机没有 GitHub 凭据（无 `gh`、无 SSH key、无 token），无法在未授权的情况下自动推送。两种方式任选：

方式 1（手动）：解压 `AiJiaLite-iOS.zip`，在 GitHub 新建仓库后把 `ios/`、`.github/`、`README_iOS.md` 上传，或：
```bash
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

方式 2（自动）：提供仓库地址 + 一个具备 `repo` 权限的 GitHub Personal Access Token（或在本机 `git config --global credential.helper store` 里放好凭据），由助手执行推送并触发 Actions。

## 署名与免责

- 原安卓作者微信：`duiin66`，原项目：https://github.com/qiquhao/aijia-lite
- 本 iOS 移植版为非官方个人学习项目，与移动爱家官方无关；使用本软件产生的任何后果由使用者自行承担。
