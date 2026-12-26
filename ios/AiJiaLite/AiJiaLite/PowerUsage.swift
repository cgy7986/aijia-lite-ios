import Foundation

/// 用电统计的本地持久化（断电记忆）。
///
/// 两种数据来源：
/// 1. 设备上报累计电量（powerConsumption / electricity_value 等）：直接采用设备读数；
///    当读数回退（设备断电/插座关闭后计量清零）时，把清零前的读数记入 historyKwh，
///    之后「累计用电」= historyKwh + 新读数，实现"断电后自动记忆，下次重新通电接着统计"。
/// 2. 设备只上报实时功率（power 或 volts×current）：按时间积分估算电量，每 3 秒采样一次，
///    仅在 App 打开设备详情页时累计；插座关闭时把本次电量记入 historyKwh 并归零本次。
/// 所有数值按 deviceId 存入 UserDefaults，App 重启、设备断电重连后都不丢失。
final class PowerUsageStore {

    static let shared = PowerUsageStore()

    private let defaults = UserDefaults.standard
    /// 单次积分最大间隔（秒）：避免 App 后台很久再回来时把整段时间都按旧功率计入
    private let maxIntegrateGap: Double = 120.0

    private func key(_ field: String, _ deviceId: String) -> String {
        return "pu_" + field + "_" + deviceId
    }

    func load(deviceId: String) -> PowerUsage {
        var u = PowerUsage()
        u.mode = defaults.integer(forKey: key("mode", deviceId))
        u.historyKwh = defaults.double(forKey: key("history", deviceId))
        u.cycleKwh = defaults.double(forKey: key("cycle", deviceId))
        if defaults.object(forKey: key("reading", deviceId)) != nil {
            u.rawReadingKwh = defaults.double(forKey: key("reading", deviceId))
        }
        u.lastPowerW = defaults.double(forKey: key("power", deviceId))
        u.lastUpdate = defaults.double(forKey: key("updated", deviceId))
        u.lastResetAt = defaults.double(forKey: key("reset", deviceId))
        return u
    }

    private func save(_ u: PowerUsage, deviceId: String) {
        defaults.set(u.mode, forKey: key("mode", deviceId))
        defaults.set(u.historyKwh, forKey: key("history", deviceId))
        defaults.set(u.cycleKwh, forKey: key("cycle", deviceId))
        if let r = u.rawReadingKwh {
            defaults.set(r, forKey: key("reading", deviceId))
        } else {
            defaults.removeObject(forKey: key("reading", deviceId))
        }
        defaults.set(u.lastPowerW, forKey: key("power", deviceId))
        defaults.set(u.lastUpdate, forKey: key("updated", deviceId))
        defaults.set(u.lastResetAt, forKey: key("reset", deviceId))
    }

    /// 记录一次采样。
    /// - Parameters:
    ///   - electric: 本次从设备参数解析出的电气读数
    ///   - switchOn: 主开关是否开启（nil 表示未识别到开关参数）
    @discardableResult
    func record(deviceId: String, electric: ElectricReading, switchOn: Bool?) -> PowerUsage {
        var u = load(deviceId: deviceId)
        let now = Date().timeIntervalSince1970
        let prevUpdate = u.lastUpdate

        if let reading = electric.energyKwh {
            if u.mode != 1 {
                // 首次使用设备读数（或从估算切换过来）：以当前读数为本次起点
                u.mode = 1
                u.rawReadingKwh = reading
                u.cycleKwh = reading
            } else if let last = u.rawReadingKwh {
                if reading + 0.0005 < last {
                    // 读数回退：设备断电或插座关闭导致计量清零 → 记住清零前读数，继续累计
                    u.historyKwh += last
                    u.cycleKwh = reading
                    u.lastResetAt = now
                } else {
                    u.cycleKwh = reading
                }
                u.rawReadingKwh = reading
            } else {
                u.rawReadingKwh = reading
                u.cycleKwh = reading
            }
            if let p = electric.power ?? electric.effectivePowerW {
                u.lastPowerW = p
            }
            u.lastUpdate = now
        } else if let powerW = electric.effectivePowerW {
            u.mode = 2
            if switchOn == false {
                // 插座已关闭：本次用电结束，记入历史累计，下次通电重新从 0 开始
                if u.cycleKwh > 0 {
                    u.historyKwh += u.cycleKwh
                    u.cycleKwh = 0
                    u.lastResetAt = now
                }
                u.lastPowerW = 0
            } else {
                if prevUpdate > 0 {
                    let gap = now - prevUpdate
                    let dt = min(max(0, gap), maxIntegrateGap)
                    u.cycleKwh += powerW * dt / 3600.0 / 1000.0
                }
                u.lastPowerW = powerW
            }
            u.lastUpdate = now
        } else {
            // 没有电气参数：只刷新时间，不动累计值
            u.lastUpdate = now
        }

        save(u, deviceId: deviceId)
        return u
    }

    /// 设备离线或读取失败：冻结积分起点，离线期间不累计，也不清空已保存的数据
    func markOffline(deviceId: String) {
        var u = load(deviceId: deviceId)
        guard u.mode == 2 else { return }
        u.lastUpdate = Date().timeIntervalSince1970
        save(u, deviceId: deviceId)
    }
}
