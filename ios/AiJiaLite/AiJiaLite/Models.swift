import Foundation

// MARK: - JSON 便捷读取（对应安卓 org.json 的 optString / optInt / optBoolean / optJSONArray / optJSONObject）

extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String {
        guard let v = self[k] else { return "" }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    func int(_ k: String, _ def: Int = 0) -> Int {
        guard let v = self[k] else { return def }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String, let i = Int(s) { return i }
        return def
    }

    func bool(_ k: String) -> Bool {
        guard let v = self[k] else { return false }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String { return s == "true" || s == "1" }
        return false
    }

    func arr(_ k: String) -> [[String: Any]] {
        guard let a = self[k] as? [Any] else { return [] }
        return a.compactMap { $0 as? [String: Any] }
    }

    func obj(_ k: String) -> [String: Any] {
        self[k] as? [String: Any] ?? [:]
    }
}

// MARK: - 模型

/// 设备列表项
struct DeviceItem: Identifiable, Equatable {
    let id: String
    var name: String
    var isOnline: Bool

    init(id: String, name: String, isOnline: Bool) {
        self.id = id
        self.name = name
        self.isOnline = isOnline
    }

    /// 对应安卓 devId() / devName()
    init(json: [String: Any]) {
        var did = json.str("deviceId")
        if did.isEmpty { did = json.str("id") }
        self.id = did
        self.isOnline = json.bool("connected")

        var nm = ""
        for p in json.arr("parameters") {
            let n = p.str("name").lowercased()
            if n == "devicename" || n == "name" {
                let v = p.str("value")
                if !v.isEmpty {
                    nm = v
                    break
                }
            }
        }
        if nm.isEmpty {
            for k in ["deviceName", "name", "desc", "typeName"] {
                let t = json.str(k)
                if !t.isEmpty {
                    nm = t
                    break
                }
            }
        }
        if nm.isEmpty { nm = did }
        self.name = nm
    }
}

/// 可控制的开关量参数（对应 parseParamsAndShow 的 ctrls 项）
struct ControlItem: Identifiable, Equatable {
    var id: String { name }
    let name: String
    var value: String
    let label: String
}

/// 设备信息里的只读参数（对应 infos 项）
struct KV: Identifiable, Equatable {
    var id: String { key + "=" + value }
    let key: String
    let value: String
}

/// 定时任务（对应 timeTask 返回项）
struct TimerTask: Identifiable {
    let id: Int
    let enabled: Bool
    let actOn: Bool
    let timeText: String
    let desc: String
    let raw: [String: Any]
}
