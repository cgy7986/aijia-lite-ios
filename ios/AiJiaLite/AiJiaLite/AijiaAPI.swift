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

    /// 对应安卓 aesHex()：AES/ECB/PKCS5Padding，结果转大写十六进制字符串。
    ///
    /// 注意：原安卓源码里的密钥 "CMc c hY1343CLKEBZ" 实际是 18 字节，AES 只接受
    /// 16/24/32 字节，原安卓版执行到 Cipher.init 同样会抛 InvalidKeyException。
    /// 此处保持同一密钥并原样抛出可读错误，不做臆测性替换。
    static func aesHex(_ s: String) throws -> String {
        let key = "CMc c hY1343CLKEBZ"
        let keyBytes = Array(key.utf8)
        let keyCount = keyBytes.count
        guard keyCount == 16 || keyCount == 24 || keyCount == 32 else {
            throw AijiaError.message("短信加密密钥长度为 \(keyCount) 字节（AES 需 16/24/32），原版接口无法发送验证码")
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

    // MARK: - 参数识别规则（对应 SWITCH_PREFIX / isControlParam / labelFor / ctrlRank）

    static let switchPrefixes = ["switch", "power", "outlet", "relay", "onoff", "plug"]

    static func isControlParam(_ name: String, _ value: String) -> Bool {
        let l = name.lowercased()
        if l == "child_lock" || l == "childlock" { return true }
        for pre in switchPrefixes where l.hasPrefix(pre) { return true }
        return value == "0" || value == "1"
    }

    static func labelFor(_ name: String) -> String {
        let l = name.lowercased()
        if l == "child_lock" || l == "childlock" { return "童锁" }
        if l == "powerstatus" || l == "power" { return "电源" }
        if l == "outletstatus" { return "插座" }
        if l == "switchstatus" { return "开关" }
        if l == "switch_led" { return "灯光" }
        if l.hasPrefix("switch_") { return "开关 " + String(name.dropFirst(7)) }
        if l == "switch" || l == "onoff" || l == "switch1" { return "开关" }
        return name
    }

    static func ctrlRank(_ label: String) -> Int {
        if label == "童锁" { return 90 }
        if label == "电源" { return 0 }
        if label.hasPrefix("开关") { return 10 }
        if label == "插座" { return 20 }
        if label == "灯光" { return 30 }
        return 50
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
