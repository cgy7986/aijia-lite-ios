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
    var typeName: String = ""
    var model: String = ""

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

        var tn = ""
        for k in ["typeName", "productName", "categoryName", "mainCategoryName", "deviceTypeName", "productDesc"] {
            let t = json.str(k)
            if !t.isEmpty {
                tn = t
                break
            }
        }
        self.typeName = tn
        var md = json.str("model")
        if md.isEmpty { md = json.str("deviceModel") }
        if md.isEmpty { md = json.str("productModel") }
        self.model = md
    }

    /// 是否可能是插座 / 开关类设备（按名称、类型名、型号中的关键词判断）
    var isSocketOrSwitch: Bool {
        let text = (name + " " + typeName + " " + model).lowercased()
        let keys = ["插座", "开关", "排插", "插排", "转换器", "通断器", "计量", "电表", "插头", "墙壁",
                    "socket", "switch", "plug", "outlet", "relay", "strip", "breaker", "meter"]
        for k in keys where text.contains(k) { return true }
        return false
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

// MARK: - 电气读数 / 用电统计

/// 参数名识别出的电气量类别
enum ElectricKind {
    case voltage
    case current
    case power
    case energy
}

/// 从设备参数里解析出的电气量（只读）
struct ElectricReading: Equatable {
    var voltage: Double? = nil       // V
    var current: Double? = nil       // A
    var power: Double? = nil         // W
    var energyKwh: Double? = nil     // kWh（设备上报的累计/周期电量）

    var voltageParam: String = ""
    var currentParam: String = ""
    var powerParam: String = ""
    var energyParam: String = ""

    var hasAny: Bool {
        return voltage != nil || current != nil || power != nil || energyKwh != nil
    }

    var hasInstant: Bool {
        return voltage != nil || current != nil || power != nil
    }

    /// 实时功率：优先用设备上报的功率，没有则用 电压 × 电流 估算
    var effectivePowerW: Double? {
        if let p = power { return p }
        if let v = voltage, let c = current { return v * c }
        return nil
    }
}

/// 单台设备的用电统计（本地持久化，实现断电记忆）
struct PowerUsage: Equatable {
    /// 模式：0 无数据 / 1 设备上报累计电量(kWh) / 2 按实时功率积分估算
    var mode: Int = 0
    /// 历史累计：设备计量清零前记住的电量（模式 1）/ 已结束的通电周期（模式 2）
    var historyKwh: Double = 0
    /// 本次/当前通电周期用电量（模式 1 = 当前读数 − sessionBaseKwh；模式 2 = 功率积分）
    var cycleKwh: Double = 0
    /// 上一次读取到的设备原始读数（kWh）
    var rawReadingKwh: Double? = nil
    /// 当前通电周期的起点读数（最近一次重新通电/计量清零时刻的设备原始读数）
    var sessionBaseKwh: Double = 0
    /// 是否已建立周期起点（用于识别旧版本数据迁移）
    var hasSession: Bool = false
    /// 最近一次重新通电（本次周期开始）的时间（Unix 秒）
    var sessionStartAt: Double = 0
    /// 上一次看到的开关状态：-1 未知 / 0 关闭 / 1 开启
    var lastSwitchOn: Int = -1
    /// 上一次实时功率（W）
    var lastPowerW: Double = 0
    /// 平滑后的平均功率（W），用于补算 App 关闭期间消耗的电量
    var avgPowerW: Double = 0
    /// 上一次采样时间（Unix 秒）
    var lastUpdate: Double = 0
    /// 最近一次检测到周期重置（读数清零 / 重新通电）的时间（Unix 秒）
    var lastResetAt: Double = 0

    /// 累计用电：模式 1 = 历史累计 + 设备当前累计读数（持续累加、不清零）；模式 2 = 历史 + 本次
    var totalKwh: Double {
        if mode == 1 { return historyKwh + (rawReadingKwh ?? 0) }
        return historyKwh + cycleKwh
    }
    var hasData: Bool { return mode != 0 }
    var isEstimated: Bool { return mode == 2 }
}
