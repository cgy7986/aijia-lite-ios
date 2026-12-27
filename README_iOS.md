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

## 功能范围（与安卓原版对齐，并在 1.2.3 扩展）

- 账号登录：密码登录（`sha1("fetion.com.cn:" + pwd)` + `md5(pwd)`）、短信验证码登录
- 设备列表：在线 / 离线状态、刷新、退出登录；新增「全部设备 / 仅插座·开关」筛选，便于在账号下快速找到插座与开关
- 开关控制：支持更多型号的插座 / 开关参数命名，包括 `outletStatus`、`powerSwitch`、`powerStatus`、`switchStatus`、`switch*`、`relay0..7`、`pwr1/pwr2`、`outlet*`、`onoff*`、`plug*`、`socket*`、值为 `0/1` 的开关量；多路开关自动编号为「开关 1 / 开关 2…」
- 设置项：`pwCutMemory` 断电记忆（设备端）、`childrenLock/childLock` 童锁、`signalLight/switch_led/energy` 指示灯
- **保护类参数（1.2.3 起只读）**：`overVoltageProtect` 过压保护、`overCurrentProtect` 过流保护、`overLoad*` 过载保护、`overTemp*/overHeat*` 过温保护在计量插座固件上只是占位/只读参数（写入后设备立刻回退为关闭，无法真正开启），因此不再生成控制卡片，也不再被当作电压 / 电流读数参与显示；原始数值仍可在「设备信息」弹窗中查看核对
- 童锁：`child_lock` / `childlock` / `childrenLock`，锁定 / 解锁
- **实时电压 / 电流 / 功率**：自动识别 `volts`、`voltage*`、`current`、`power`、`watts` 等参数（含 `220.5V`、`0.35A`、`12W` 等带单位写法），详情页「用电统计」卡片显示，每 3 秒静默刷新；无功率字段时用 电压 × 电流 估算
- **用电量统计与断电记忆（1.2.4 起区分「本次」与「累计」）**：识别 `powerConsumption`、`electricity*`、`kwh`、`sub_electricity_hour|day|week|month*`（Wh 自动换算 kWh）等设备累计电量；显示「本次用电」「累计用电」，按设备 ID 持久化在本机 `UserDefaults` / `SharedPreferences`：
  - **累计用电**：设备计量读数本身持续累加、不清零（`historyKwh + 当前设备读数`）；设备读数回退 / 清零时，把清零前读数记入 `historyKwh`，累计不丢。
  - **本次用电**：`当前读数 − 最近一次重新通电时刻的读数`。以下三种情况自动开启新周期（本次归零、重新起算）：① 观察到开关「关 → 开」；② 设备读数回退（整机断电重启致计量清零）；③ App 关闭期间错过断电→通电时，按设备的定时任务（如 00:10 关、06:50 开）推算上次断电/通电时刻，并用平均功率估算断电期间的电量补到基数，使本次只统计最近一次通电之后的用电。
  - 旧版本数据自动迁移：升级后以当前读数作为起点，本次从 0 起重新统计，累计保留历史。
  - 若设备只上报实时功率（无累计电量参数），仍按 3 秒采样做功率积分估算；插座关闭时把本次电量并入累计并归零。
  - App 重启、设备离线重连均不丢失；详情页提示文案会显示本次周期的起始时间（如「本次用电：自 12-27 06:50 起单独统计」）。
- 定时任务：查看、添加（时/分、星期重复、打开/关闭）、启用 / 停用、删除
- 倒计时：N 分钟后打开或关闭（seconds cron 触发）
- 设备信息：固件 / 软件版本等只读参数 + 设备 ID，支持重命名
- 布局修复（1.2.2）：控制卡片名称抗压缩优先级提高到 999 并允许两行按字符换行，不再被右侧按钮挤压成「ov…」「po…」只剩第一个字；定时卡片说明文字与设备列表名称同步加固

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

## 安卓版（Android 8.0+，与 iOS 同仓库）

安卓版与 iOS 1.2.4 功能、界面一致，纯 Java + Android 平台 API 实现（`android.jar` + `org.json`，零第三方依赖、无 Gradle/AGP），用 `aapt2` + `javac` + `d8` + `zipalign` + `apksigner` 脚本化构建。

| 项目 | 值 |
|---|---|
| 包名 | `com.lcs.aijialite`（与官方「移动爱家」不同，可共存） |
| 应用名 | 爱家Lite |
| 最低系统 | Android 8.0（API 26），向上兼容更高版本 |
| targetSdk | 33 |
| 版本 | 1.2.4（versionCode 7） |
| 签名 | 自签名 keystore `android/aijialite.p12`（PKCS12，RSA 2048，alias `aijialite`，store/key 密码 `aijialite`） |
| 产物 | `AiJiaLite-android.apk`（GitHub Actions artifact `AiJiaLite-android-apk`） |

### 功能对照（与 iOS 1.2.4 一致）

- 登录：密码登录 + 短信验证码登录（同一修复后的 AES 密钥 `CMCCHY1343CLKEBZ`）
- 设备列表：在线 / 离线状态、刷新、退出登录、「全部设备 / 仅插座·开关」筛选，名称两行显示不截断
- 开关控制：同 iOS 的参数识别规则（`outletStatus`、`powerSwitch`、`switch*`、`relay0..7`、多路自动编号等），控制失败自动回滚按钮状态
- 用电统计卡片：电压 / 电流 / 功率实时读数 + 本次 / 累计用电；1.2.4 起「本次用电」按最近一次重新通电重新起算（关→开、计量清零、App 关闭期间由定时任务 cron 推断断电/通电时刻），「累计用电」持续累加不清零；设备计量优先，仅功率时按 3 秒采样积分估算；本机 `SharedPreferences` 持久化断电记忆，App 重启 / 设备离线重连继续累计
- 保护类参数只读：过压 / 过流 / 过载 / 过温不生成控制卡片，保留在「设备信息」弹窗
- 定时任务（查看 / 添加 / 启停 / 删除）与倒计时、设备重命名
- 详情页每 3 秒静默刷新，`onPause` 暂停、`onResume` 恢复；「设备信息」弹窗显示全部原始参数

### 目录结构

```
android/
├── ci_build.sh                         # 无 Gradle 构建脚本：aapt2 → javac → d8 → zipalign → apksigner
├── aijialite.p12                       # 自签名 keystore（仓库公开，仅用于统一签名）
└── app/src/main/
    ├── AndroidManifest.xml             # 包名 com.lcs.aijialite，minSdk 26，targetSdk 33
    ├── res/values/strings.xml          # 应用名「爱家Lite」
    ├── res/drawable/ic_launcher.png    # 图标（沿用原版）
    └── java/com/lcs/aijialite/
        ├── MainActivity.java           # 界面、网络、登录、定时、用电卡片渲染
        ├── AijiaRules.java             # 参数识别 / 控制项判定 / 排序 / 电气量解析（对齐 iOS AijiaAPI）
        └── PowerUsage.java             # 用电统计本地持久化（本次/累计切分 + 定时任务 cron 推断，对齐 iOS PowerUsageStore）
```

### 构建与安装

- 云端构建：`.github/workflows/build-apk.yml`（ubuntu-latest + JDK 17，Android SDK 预装），push `android/**` 或手动触发；成功后下载 artifact `AiJiaLite-android-apk` 中的 `AiJiaLite-android.apk`；失败时查看 `build-apk-log` 里的 `build.log`。
- 本地构建：安装 JDK 17 + Android SDK build-tools（含 `aapt2`、`d8.jar`、`zipalign`、`apksigner.jar`），在 `android/` 下执行 `bash ci_build.sh`，产物 `android/AiJiaLite-android.apk`。
- 安装：把 APK 传到 Android 8.0 及以上手机，允许「安装未知来源应用」后安装；自签名包不能覆盖官方版，但可与官方版同时安装。
- 安全提示：keystore 随仓库公开，仅用于让同一套签名的测试包可以相互覆盖升级，不具备保密性；如需正式发布请替换为自己的 keystore。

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
    ├── Cards.swift              # ControlCardView / TimerCardView / UsageCardView（用电统计）
    ├── Components.swift         # 输入框、按钮、布局辅助
    ├── ModalView.swift          # 通用居中弹窗（含键盘避让）
    ├── Icons.swift              # LineIconView / IconCircleView（UIBezierPath 绘制）
    ├── AppModel.swift           # 业务逻辑与接口调用（回调式）
    ├── AijiaAPI.swift           # 网络、MD5/SHA1/AES(CommonCrypto)、Cookie、参数/cron 规则（含电气量识别）
    ├── PowerUsage.swift         # 用电统计本地持久化（本次/累计切分、开关状态、定时任务 cron 推断）
    ├── Models.swift             # DeviceItem / ControlItem / KV / TimerTask / ElectricReading / PowerUsage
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
5. **电气参数名因设备型号而异**：`volts` / `current` / `power` / `powerConsumption` / `outletStatus` / `powerSwitch` / `overCurrentProtect` / `overVoltageProtect` / `pwCutMemory` 等参数名取自和家亲插座（惠桔 X1S、博联 SP5F-CNA、飞利浦 SPB9010W、P8 排插）实测兼容的第三方插件 [yeah586/hejiaqin](https://github.com/yeah586/hejiaqin)，并做了更宽泛的关键字/单位匹配。若某型号使用完全不同的参数名，详情页「设备信息」弹窗可看到全部原始参数，可据此反馈补充映射。
6. **用电统计为本地统计（1.2.4 语义）**：设备只上报一个持续累加的累计读数（`powerConsumption`）。「累计用电」= 历史清零前电量 + 设备当前读数，持续累加不清零；「本次用电」= 当前读数 − 最近一次重新通电时刻的读数，重新通电后重新起算。切分精度取决于触发条件：① App 在前台观察到开关「关→开」时最准确；② 设备整机断电导致计量读数回退时按回退点切分；③ App 关闭期间错过断电→通电时，按设备上启用中的定时任务 cron（例如 00:10 关 / 06:50 开）推算最近一次通电时刻，并以平滑平均功率估算断电期间消耗补到基数——若设备断电期间实际负载波动大，或该次断电/通电并非由定时任务产生（无定时任务可推断），则本次用电的起点与真实值会有偏差，需要 App 至少观察到一次关→开或读数回退来校准。设备只上报实时功率时按 3 秒采样积分估算（仅在打开设备详情页时累计，离线期间不累计），与电表读数可能存在偏差，仅供个人参考。旧版本升级后本次从 0 起算、累计保留。
7. 接口来自对官方 App 的抓包与反编译，官方更新后可能失效；仅限个人学习自用，请勿用于商业或非法用途。
8. **过压 / 过流保护无法真正开启（1.2.3 结论）**：实测该类计量插座（惠桔 X1S 等）固件虽上报 `overVoltageProtect` / `overCurrentProtect` 参数，但对这两个参数的写入会被设备立即回退为关闭（原版 App 与本 App 均如此）；查阅第三方插件 [yeah586/hejiaqin](https://github.com/yeah586/hejiaqin) 源码也仅对博联 `SP5F-CNA` 开放这两个实体（X1S 等型号不含）。因此 1.2.3 起不再把这两个参数作为可切换的控制卡片，也不再将其数值当作电压/电流读数；原始值可在「设备信息」中查看。未从 AndLink 官方文档获得条款级确认，结论基于第三方实现与实测行为。

## 推送到 GitHub

已推送至个人仓库：https://github.com/cgy7986/aijia-lite-ios （`main` 分支：`ios/`、`android/`、`.github/`、`README_iOS.md`）。

云端构建已通过（GitHub Actions、macos-15-intel、Xcode 16.4、iPhoneOS 18.5 SDK）。最新 **1.2.4 (build 7)** 产物校验（Commit `4a6a503`，对应工作流运行 `52058229244`）：
`CFBundleIdentifier=com.lcs.aijialite`、`CFBundleDisplayName=爱家Lite`、`CFBundleShortVersionString=1.2.4`、`CFBundleVersion=7`、`MinimumOSVersion=13.0`、Mach-O `LC_BUILD_VERSION minos=13.0.0`（SDK 18.5.0）、`arm64`；二进制内包含 AES 密钥字符串 `CMCCHY1343CLKEBZ` 及用电统计相关符号 `PowerUsageStore`、`PowerSchedule`、`sessionBaseKwh`、`latestHints`、`prevFireTime`、`avgPowerW`、`lastSwitchOn`；无签名痕迹（未签名包）；IPA 大小 269,648 字节，`SHA256=5101d66013f388cd41f4cb850c6126a533db2dc1b97a7cec8f9c7200d34e0361`。

安卓版 **1.2.4 (versionCode 7)** 产物校验（Commit `4a6a503`，工作流 `Build Android APK`，运行 `52058229289`）：
`package=com.lcs.aijialite`、`application-label=爱家Lite`、`versionName=1.2.4`、`versionCode=7`、`minSdkVersion=26`（Android 8.0）、`targetSdkVersion=33`、`uses-permission=INTERNET`；`apksigner verify` v2=true、v3=true（v1=false，Android 8+ 不受影响）；dex 内含 `PowerUsageStore`、`latestHints`、`prevFireTime`、`sessionBaseKwh`、`avgPowerW`、`lastSwitchOn`；APK 大小 66,013 字节，`SHA256=7aad72d55f6db2fefe7f1982720ce1a10530b48330e0df429c52a7b5ba56f072`。

> **1.2.4 (build 7 / versionCode 7)** 修复「本次用电」与「累计用电」永远相同的问题：设备仅上报一个持续累加的计量读数，旧版把该读数同时当作本次与累计；现改为累计 = 历史 + 设备读数（持续累加不清零），本次 = 当前读数 − 最近一次重新通电时刻读数（关→开、计量读数回退、App 关闭期间按定时任务 cron 推断通电时刻三种触发重算，断电期间用平均功率补算基数），旧数据升级后本次从 0 起算。
>
> **1.2.3 (build 6，iOS)** 起过压/过流保护参数（`overVoltageProtect`/`overCurrentProtect` 等）改为只读：实测写入后设备立即回退为关闭，该类计量插座固件仅上报占位值，因此不再生成控制卡片，也不再作为电压/电流读数显示，原始值保留在「设备信息」中可查。iOS 1.2.3 (build 6) 产物（运行 `51905325950`）：IPA 264,686 字节，`SHA256=f51bb785b54b30dde1ba7ea71250a4e3dcf80b98a617e7a289a15278b7564f84`；安卓 1.2.3 (versionCode 6)（运行 `51905326011`）：APK 66,013 字节，`SHA256=f0e6a7034846afc2a9ec8b2f1323cbf1f63808317b854f5d974f92b76e17c3f3`。
>
> 1.2.1 (build 4，Commit `9122e42`，运行 `51892387823`) 修正短信验证码 AES 密钥为官方真实密钥 `CMCCHY1343CLKEBZ`（原版 18 字节非法密钥导致 `InvalidKeyException`），IPA 233,782 字节，`SHA256=7722b183798e8f07db62caf1013f34696bd0a2d95f16311e588f41057f04afac`。
>
> 1.2.2 (build 5) 修复控制卡片/定时卡片/设备名称被挤压截断；新增实时电压、电流、功率与本次/累计用电统计及本地持久化的断电记忆；扩展插座/开关参数命名兼容并新增设备列表「仅插座/开关」筛选。

如需推送其他仓库：

```bash
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

## 署名与免责

- 原安卓作者微信：`duiin66`，原项目：https://github.com/qiquhao/aijia-lite
- 本 iOS 移植版为非官方个人学习项目，与移动爱家官方无关；使用本软件产生的任何后果由使用者自行承担。
