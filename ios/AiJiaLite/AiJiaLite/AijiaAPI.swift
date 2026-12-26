import Foundation
import CommonCrypto

enum AijiaError: Error, LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let m):
            return m
        }
    }
}

struct HTTPResult {
    let status: Int
    let body: String
    let headers: [AnyHashable: Any]
}

/// 网络 + 加解密 + 参数规则，逐条移植自原安卓版 MainActivity.java。
/// 全部使用 URLSession 回调（不使用 async/await，保证 iOS 10 可运行）。
final class AijiaAPI {
    static let base = "https://andlink.komect.com:443"
    static let loginBase = "https://base.hjq.komect.com"
    static let ua = "UniApp;HjqAppCategory/Phone"
    static let ver = "9.7.0"

    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 30
        session = URLSession(configuration: cfg)
    }

    /// 对应安卓 Http.request（connectTimeout 15s / readTimeout 20s）。
    /// completion 在后台线程回调，调用方自行切回主线程。
    func request(_ method: String,
                 _ urlString: String,
                 body: String? = nil,
                 headers: [String: String] = [:],
                 completion: @escaping (Result<HTTPResult, AijiaError>) -> Void) {
        guard let url = URL(string: urlString) else {
            completion(.failure(AijiaError.message("无效地址")))
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let body = body {
            req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = Data(body.utf8)
        }
        session.dataTask(with: req) { data, resp, err in
            if let err = err {
                completion(.failure(AijiaError.message(err.localizedDescription)))
                return
            }
            let http = resp as? HTTPURLResponse
            let text = String(data: data ?? Data(), encoding: .utf8) ?? ""
            completion(.success(HTTPResult(status: http?.statusCode ?? 0, body: text, headers: http?.allHeaderFields ?? [:])))
        }.resume()
    }

    // MARK: - JSON

    static func json(_ text: String) -> [String: Any] {
        guard let d = text.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d, options: []),
              let dict = o as? [String: Any] else { return [:] }
        return dict
    }

    static func jsonString(_ obj: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: []),
              let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    // MARK: - 摘要 / 加密

    static func md5(_ s: String) -> String {
        let data = Data(s.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        _ = data.withUnsafeBytes { buf in
            CC_MD5(buf.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func sha1(_ s: String) -> String {
        let data = Data(s.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        _ = data.withUnsafeBytes { buf in
            CC_SHA1(buf.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// 对应官方客户端 uniAuth 登录接口的手机号加密：
    /// AES/ECB/PKCS5Padding，密钥为 16 字节 `CMCCHY1343CLKEBZ`（取自官方 10.13.0 客户端字符串池），
    /// 明文手机号 UTF-8 字节加密后转大写十六进制字符串。
    /// 已对 `/login/user/uniAuth/sendSmsCode` 实测：返回 code=1000000。
    static func aesHex(_ s: String) throws -> String {
        let key = "CMCCHY1343CLKEBZ"
        let keyBytes = Array(key.utf8)
        let keyCount = keyBytes.count
        guard keyCount == 16 || keyCount == 24 || keyCount == 32 else {
            throw AijiaError.message("短信加密密钥长度为 \(keyCount) 字节（AES 需 16/24/32）")
        }
        let inBytes = Array(s.utf8)
        let inCount = inBytes.count
        var out = [UInt8](repeating: 0, count: inCount + 16)
        let outCount = out.count
        var numOut = 0
        let status = keyBytes.withUnsafeBytes { keyPtr in
            inBytes.withUnsafeBytes { inPtr in
                out.withUnsafeMutableBytes { outPtr in
                    CCCrypt(CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode),
                            keyPtr.baseAddress, keyCount, nil,
                            inPtr.baseAddress, inCount,
                            outPtr.baseAddress, outCount,
                            &numOut)
                }
            }
        }
        guard status == 0, numOut > 0 else {
            throw AijiaError.message("AES 加密失败(\(status))")
        }
        return out.prefix(numOut).map { String(format: "%02X", $0) }.joined()
    }

    // MARK: - Cookie

    /// 对应安卓 findCookie()：从 Set-Cookie 中取出指定键的值
    static func findCookie(_ headers: [AnyHashable: Any], _ key: String) -> String {
        let seps = CharacterSet(charactersIn: ";,\r\n")
        for (k, v) in headers {
            guard let ks = k as? String, ks.lowercased() == "set-cookie" else { continue }
            let s = "\(v)"
            for token in s.components(separatedBy: seps) {
                let t = token.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix(key + "=") {
                    let val = String(t.dropFirst(key.count + 1)).trimmingCharacters(in: .whitespaces)
                    if !val.isEmpty { return val }
                }
            }
        }
        return ""
    }

    // MARK: - 参数识别规则（原 SWITCH_PREFIX / isControlParam / labelFor / ctrlRank 的扩展版）
    // 兼容更多插座/开关型号的命名：outletStatus / powerSwitch / powerStatus / switchStatus / switch_1 /
    // relay0 / pwr1 / overCurrentProtect / overVoltageProtect / pwCutMemory / childrenLock / signalLight 等，
    // 并把电气量（volts / current / power / powerConsumption / electricity_* / sub_power* ...）从可控制项中剥离。

    /// 去掉大小写、下划线、连字符和空格，便于匹配不同命名风格
    static func compactName(_ name: String) -> String {
        let lower = name.lowercased()
        return lower.components(separatedBy: CharacterSet(charactersIn: "_- \t")).joined()
    }

    /// 从参数值中提取数值：兼容 "220.5"、"220.5V"、"0.35 A"、"1.23kWh" 等写法
    static func parseNumber(_ raw: String) -> (value: Double, unit: String)? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s == "--" { return nil }
        let pattern = "[+-]?[0-9]+(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?"
        guard let r = s.range(of: pattern, options: .regularExpression) else { return nil }
        let numStr = String(s[r])
        guard let v = Double(numStr), v.isFinite else { return nil }
        let unit = String(s[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return (v, unit)
    }

    /// 电量统一换算成 kWh：Wh / electricity_hour|day|week|month / sub_electricity* 除以 1000
    static func energyToKwh(_ name: String, _ value: Double, _ unit: String) -> Double {
        let c = compactName(name)
        let u = unit.lowercased()
        if c.contains("kwh") || u.contains("kwh") || u == "度" { return value }
        if u.contains("wh") { return value / 1000.0 }
        if c.contains("hour") || c.contains("day") || c.contains("week") || c.contains("month") || c.hasPrefix("subelectricity") {
            return value / 1000.0
        }
        return value
    }

    /// 是否带有明确的开关类参数名（用于判断裸名 `power` 是"功率"还是"电源开关"）
    static func hasDedicatedSwitch(_ name: String) -> Bool {
        let c = compactName(name)
        if c == "outletstatus" || c == "powerswitch" || c == "powerstatus" || c == "switchstatus" || c == "switch" || c == "onoff" {
            return true
        }
        for pre in ["switch", "outlet", "relay", "onoff", "plug", "socket", "pwr"] where c.hasPrefix(pre) {
            return true
        }
        return false
    }

    /// 尝试把参数识别为电气读数；不是电气参数返回 nil。
    static func electricKindOf(_ name: String, _ value: String, dedicatedSwitch: Bool) -> (kind: ElectricKind, value: Double, param: String)? {
        let c = compactName(name)
        if c.isEmpty { return nil }
        // 保护类参数只读：不当作电压/电流/功率读数，避免 overVoltageProtect=0 被误识别为 0V
        if c.contains("protect") || c.hasPrefix("overcurrent") || c.hasPrefix("overvoltage") || c.hasPrefix("overload")
            || c.hasPrefix("overtemp") || c.hasPrefix("overheat") { return nil }
        guard let parsed = parseNumber(value) else { return nil }
        let v = parsed.value
        let unit = parsed.unit
        let rawTrim = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let binary = (rawTrim == "0" || rawTrim == "1")

        // 1) 累计/周期电量
        let explicitEnergy = c.contains("powerconsumption") || c.contains("electricity") || c.contains("kwh")
            || c.contains("用电量") || c.contains("电量") || c.contains("电能") || c.contains("能耗")
            || ((c.contains("energy") || c == "elec") && !binary)
        if explicitEnergy {
            return (.energy, energyToKwh(name, v, unit), name)
        }
        // 2) 电压
        if c.contains("volts") || c.contains("voltage") || c.contains("volt") || c.contains("电压") {
            if binary && (c.contains("protect") || c.contains("status")) { return nil }
            return (.voltage, v, name)
        }
        // 3) 电流（排除 overCurrentProtect / currentProtect 等保护开关）
        if (c.contains("current") || c == "amp" || c == "amps" || c.contains("ampere") || c.contains("电流"))
            && !c.contains("protect") && !c.contains("overcurrent") {
            return (.current, v, name)
        }
        // 4) 功率（排除 powerSwitch / powerStatus / powerConsumption / pwCutMemory 等）
        let powerName = c == "power" || c == "watts" || c == "watt" || c == "realpower" || c == "activepower"
            || c.contains("powerw") || c.contains("subpower") || c.contains("instantpower") || c.contains("功率")
        let excluded = c.contains("consumption") || c.contains("switch") || c.contains("status") || c.contains("protect")
            || c.contains("save") || c.contains("memory") || c.contains("onoff")
        if powerName && !excluded {
            // 旧设备没有专门开关参数、且 power 取值只有 0/1 时，按原安卓版逻辑当"电源"开关处理
            if c == "power" && binary && !dedicatedSwitch && unit.isEmpty && rawTrim.count == 1 { return nil }
            return (.power, v, name)
        }
        return nil
    }

    static func isControlParam(_ name: String, _ value: String) -> Bool {
        let c = compactName(name)
        if c == "childlock" || c == "childrenlock" { return true }
        if c == "outletstatus" || c == "powerswitch" || c == "powerstatus" || c == "switchstatus" { return true }
        if c == "signallight" || c == "switched" || c == "pwcutmemory" || c == "powercutmemory" || c == "poweroffmemory" { return true }
        // 实测这类计量插座只上报 overCurrentProtect / overVoltageProtect 占位参数（或阈值），写入后会被设备回退，不是可切换开关：
        // 统一归为只读参数（在「设备信息」里仍可见），不再生成控制卡片。
        if c.contains("protect") || c.hasPrefix("overcurrent") || c.hasPrefix("overvoltage") || c.hasPrefix("overload")
            || c.hasPrefix("overtemp") || c.hasPrefix("overheat") { return false }
        for pre in ["switch", "outlet", "relay", "onoff", "plug", "socket", "pwr", "light"] where c.hasPrefix(pre) {
            return true
        }
        if c.hasPrefix("power") {
            if c.contains("switch") || c.contains("status") || c.contains("memory") { return true }
            if c.hasPrefix("poweron") || c.hasPrefix("poweroff") { return value == "0" || value == "1" }
            return value == "0" || value == "1"
        }
        return value == "0" || value == "1"
    }

    private static func splitTrailingDigits(_ s: String) -> (base: String, digits: String) {
        let chars = Array(s)
        var i = chars.count
        while i > 0 {
            let ch = chars[i - 1]
            if ch >= "0" && ch <= "9" { i -= 1 } else { break }
        }
        return (String(chars[0..<i]), String(chars[i..<chars.count]))
    }

    private static func trimIndex(_ digits: String) -> String {
        var s = digits
        while s.count > 1 && s.hasPrefix("0") { s.removeFirst() }
        return s
    }

    static func labelFor(_ name: String) -> String {
        let c = compactName(name)
        if c == "childlock" || c == "childrenlock" { return "童锁" }
        if c == "outletstatus" { return "插座" }
        if c == "powerswitch" { return "开关" }
        if c == "powerstatus" || c == "power" { return "电源" }
        if c == "switchstatus" || c == "switch" || c == "onoff" || c == "onoffstatus" || c == "switch1" { return "开关" }
        if c == "signallight" || c == "switchled" || c == "led" || c == "energy" { return "指示灯" }
        if c == "pwcutmemory" || c == "powercutmemory" || c == "poweroffmemory" { return "断电记忆" }

        // 带编号的多路开关/插座：switch_1 / switch1 / relay0 / pwr1 / outletStatus1 / powerSwitch2 ...
        let (base, digits) = splitTrailingDigits(c)
        if !digits.isEmpty {
            if base == "relay" || base == "relaystatus" {
                return "开关 \((Int(digits) ?? 0) + 1)"
            }
            for pre in ["outletstatus", "outlet", "socketstatus", "socket", "plugstatus", "plug"] where base == pre {
                return "插座 " + trimIndex(digits)
            }
            for pre in ["powerswitch", "switchstatus", "switch", "onoffstatus", "onoff", "pwr", "pwrstatus"] where base == pre {
                return "开关 " + trimIndex(digits)
            }
            for pre in ["light", "lightstatus", "lamp", "led"] where base == pre {
                return "灯光 " + trimIndex(digits)
            }
        }
        if c.hasPrefix("switch") { return "开关 " + String(name.dropFirst(6)) }
        return name
    }

    static func isSwitchLabel(_ label: String) -> Bool {
        if label == "插座" || label == "电源" || label == "开关" || label == "灯光" { return true }
        if label.hasPrefix("开关") || label.hasPrefix("插座") || label.hasPrefix("灯光") { return true }
        return false
    }

    static func ctrlRank(_ label: String) -> Int {
        if label == "童锁" { return 90 }
        if label == "插座" || label.hasPrefix("插座") { return 0 }
        if label == "开关" || label.hasPrefix("开关") { return 1 }
        if label == "电源" { return 2 }
        if label == "灯光" || label.hasPrefix("灯光") || label == "指示灯" { return 20 }
        if label == "断电记忆" { return 40 }
        return 50
    }

    /// 多个电量参数同时存在时（powerConsumption / electricity_day / electricity_month ...）的取舍优先级
    static func energyPriority(_ name: String) -> Int {
        let c = compactName(name)
        if c.contains("powerconsumption") { return 0 }
        if c.contains("electricityvalue") || c == "electricity" || c == "elec" { return 1 }
        if c.contains("kwh") || c.contains("total") { return 2 }
        if c.contains("electricity") || c.contains("energy") || c.contains("电量") { return 5 }
        return 10
    }

    /// 把 parameters/get 返回的 parameters 拆成：可控制项（已排序）、只读参数、电气读数
    static func parseParams(_ params: [[String: Any]]) -> (ctrls: [ControlItem], infos: [KV], electric: ElectricReading) {
        var names: [(String, String)] = []
        for p in params {
            let n = p.str("name")
            if n.isEmpty { continue }
            names.append((n, p.str("value")))
        }
        var dedicated = false
        for (n, _) in names where hasDedicatedSwitch(n) {
            dedicated = true
            break
        }

        var ctrls: [ControlItem] = []
        var infos: [KV] = []
        var elec = ElectricReading()
        var energyCandidates: [(priority: Int, kwh: Double, name: String)] = []

        for (n, v) in names {
            if let e = electricKindOf(n, v, dedicatedSwitch: dedicated) {
                switch e.kind {
                case .voltage:
                    if elec.voltage == nil { elec.voltage = e.value; elec.voltageParam = n }
                case .current:
                    if elec.current == nil { elec.current = e.value; elec.currentParam = n }
                case .power:
                    if elec.power == nil { elec.power = e.value; elec.powerParam = n }
                case .energy:
                    energyCandidates.append((priority: energyPriority(n), kwh: e.value, name: n))
                }
                // 电气参数同时保留在只读列表里（设备信息弹窗可看到原始名称与数值）
                infos.append(KV(key: n, value: v))
                continue
            }
            if isControlParam(n, v) {
                ctrls.append(ControlItem(name: n, value: v, label: labelFor(n)))
            } else {
                infos.append(KV(key: n, value: v))
            }
        }
        energyCandidates.sort { a, b in
            if a.priority != b.priority { return a.priority < b.priority }
            return a.name < b.name
        }
        if let best = energyCandidates.first {
            elec.energyKwh = best.kwh
            elec.energyParam = best.name
        }
        ctrls.sort { a, b in
            let ra = ctrlRank(a.label)
            let rb = ctrlRank(b.label)
            if ra != rb { return ra < rb }
            return a.label < b.label
        }
        return (ctrls, infos, elec)
    }

    // MARK: - 定时 cron 解析（对应 parseSchedule）

    static func parseSchedule(_ t: [String: Any]) -> (hm: String, desc: String) {
        let sch = t.str("schedule")
        let type = t.int("scheduleType", 1)
        let f = sch.components(separatedBy: " ")
        var hm = ""
        var desc = sch
        if f.count >= 6 {
            if let hh = Int(f[2]), let mi = Int(f[1]) {
                hm = String(format: "%02d:%02d", hh, mi)
            } else {
                hm = ""
            }
            if type == 2 {
                desc = "倒计时 · \(f[4])月\(f[3])日 \(hm) 执行"
            } else if f.count == 7 && f[6] != "*" && f[6] != "?" {
                desc = "仅一次 · \(f[6])-\(f[4])-\(f[3])"
            } else {
                let dow = f[5]
                if dow == "1,2,3,4,5,6,7" || dow == "*" || dow == "?" {
                    desc = "每天"
                } else {
                    let names = ["", "日", "一", "二", "三", "四", "五", "六"]
                    var sb = "每周 "
                    for d in dow.components(separatedBy: ",") {
                        if let k = Int(d.trimmingCharacters(in: .whitespaces)), k >= 1, k <= 7 {
                            sb += names[k] + " "
                        }
                    }
                    desc = sb.trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return (hm, desc)
    }
}
