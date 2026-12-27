import Foundation

/// 定时任务推断出的最近一次「断电 / 通电」事件时间（Unix 秒），用于 App 关闭期间错过开关动作时
/// 仍能把「本次用电」切到新的一次通电周期。
struct PowerScheduleHints {
    /// 最近一次由定时任务触发的「打开设备」（通电）时间，0 表示无
    var lastOnAt: Double = 0
    /// 最近一次由定时任务触发的「关闭设备」（断电）时间，0 表示无
    var lastOffAt: Double = 0
}

/// 用电统计的本地持久化（断电记忆）。
///
/// 语义（与用户预期一致）：
/// - 「累计用电」：设备上报的累计计量读数（powerConsumption 等）加上设备计量清零前记住的历史，
///   持续累加、不清零；设备计数回退（整机断电/计量清零）时把清零前读数记入 historyKwh。
/// - 「本次用电」：自最近一次重新通电起消耗的电量 = 当前读数 − 通电时刻读数（sessionBaseKwh）。
///   以下情况会开启新的一次通电周期：
///   1. 观察到开关从「关闭」变为「开启」（App 打开时轮询到；断电期间读数不变，所以基数准确）；
///   2. 设备计量读数回退（整机断电重启，计量清零）；
///   3. App 关闭期间错过了「断电→通电」，但设备的定时任务（如每晚 00:10 关、06:50 开）
///      显示这段空档里发生过一次先关后开：以空档前最后一次采样为基准，按平均功率补算到
///      定时关闭时刻，作为新周期的起点读数。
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
        if defaults.object(forKey: key("base", deviceId)) != nil {
            u.sessionBaseKwh = defaults.double(forKey: key("base", deviceId))
            u.hasSession = true
        }
        u.sessionStartAt = defaults.double(forKey: key("sessstart", deviceId))
        if defaults.object(forKey: key("switch", deviceId)) != nil {
            u.lastSwitchOn = defaults.integer(forKey: key("switch", deviceId))
        }
        u.lastPowerW = defaults.double(forKey: key("power", deviceId))
        u.avgPowerW = defaults.double(forKey: key("avgpower", deviceId))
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
        if u.hasSession {
            defaults.set(u.sessionBaseKwh, forKey: key("base", deviceId))
        } else {
            defaults.removeObject(forKey: key("base", deviceId))
        }
        defaults.set(u.sessionStartAt, forKey: key("sessstart", deviceId))
        if u.lastSwitchOn >= 0 {
            defaults.set(u.lastSwitchOn, forKey: key("switch", deviceId))
        } else {
            defaults.removeObject(forKey: key("switch", deviceId))
        }
        defaults.set(u.lastPowerW, forKey: key("power", deviceId))
        defaults.set(u.avgPowerW, forKey: key("avgpower", deviceId))
        defaults.set(u.lastUpdate, forKey: key("updated", deviceId))
        defaults.set(u.lastResetAt, forKey: key("reset", deviceId))
    }

    /// 记录一次采样。
    /// - Parameters:
    ///   - electric: 本次从设备参数解析出的电气读数
    ///   - switchOn: 主开关是否开启（nil 表示未识别到开关参数）
    ///   - hints: 定时任务推断出的最近通电/断电时间（App 关闭期间错过开关动作时用于切分本次用电）
    @discardableResult
    func record(deviceId: String, electric: ElectricReading, switchOn: Bool?, hints: PowerScheduleHints = PowerScheduleHints()) -> PowerUsage {
        var u = load(deviceId: deviceId)
        let now = Date().timeIntervalSince1970
        let prevUpdate = u.lastUpdate

        if let reading = electric.energyKwh {
            let p = electric.power ?? electric.effectivePowerW
            if let p = p {
                if u.avgPowerW <= 0 {
                    u.avgPowerW = p
                } else {
                    // 平滑平均功率，供 App 关闭期间补算使用
                    u.avgPowerW = u.avgPowerW * 0.8 + p * 0.2
                }
                u.lastPowerW = p
            }
            if u.mode != 1 || !u.hasSession || u.rawReadingKwh == nil {
                // 首次使用设备读数 / 从估算切换 / 旧版本升级迁移：读数即为累计起点，本次从 0 起统计
                u.mode = 1
                u.rawReadingKwh = reading
                u.sessionBaseKwh = reading
                u.sessionStartAt = now
                u.hasSession = true
                u.cycleKwh = 0
                if let sw = switchOn { u.lastSwitchOn = sw ? 1 : 0 }
            } else {
                let last = u.rawReadingKwh ?? reading
                if reading + 0.0005 < last {
                    // 设备计量清零（整机断电重启/计量复位）：清零前读数记入累计历史，本次从新读数重新开始
                    u.historyKwh += last
                    u.rawReadingKwh = reading
                    u.sessionBaseKwh = reading
                    u.sessionStartAt = now
                    u.hasSession = true
                    u.cycleKwh = 0
                    u.lastResetAt = now
                    if let sw = switchOn { u.lastSwitchOn = sw ? 1 : 0 }
                } else {
                    u.rawReadingKwh = reading
                    var newSession = false
                    if let sw = switchOn {
                        let cur = sw ? 1 : 0
                        if u.lastSwitchOn == 0 && cur == 1 {
                            // 观察到「关闭 → 开启」：重新通电，本次从当前读数重新统计
                            // （关闭期间无负载，读数不变，因此当前读数就是断电时刻读数，基数准确）
                            u.sessionBaseKwh = reading
                            u.sessionStartAt = now
                            newSession = true
                        }
                        u.lastSwitchOn = cur
                    }
                    // App 关闭期间错过了「断电 → 通电」：依据设备定时任务推断是否发生过一次先关后开
                    if !newSession && prevUpdate > 0
                        && hints.lastOnAt > prevUpdate && hints.lastOffAt > prevUpdate
                        && hints.lastOffAt < hints.lastOnAt && hints.lastOnAt > u.sessionStartAt {
                        let gapHours = max(0, hints.lastOffAt - prevUpdate) / 3600.0
                        let estBase = last + u.avgPowerW * gapHours / 1000.0
                        u.sessionBaseKwh = max(last, min(reading, estBase))
                        u.sessionStartAt = hints.lastOnAt
                        newSession = true
                    }
                    u.cycleKwh = max(0, reading - u.sessionBaseKwh)
                }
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
                u.lastSwitchOn = 0
            } else {
                if prevUpdate > 0 {
                    let gap = now - prevUpdate
                    let dt = min(max(0, gap), maxIntegrateGap)
                    u.cycleKwh += powerW * dt / 3600.0 / 1000.0
                }
                u.lastPowerW = powerW
                if let sw = switchOn { u.lastSwitchOn = sw ? 1 : 0 }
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

/// 解析定时任务的 cron 表达式，推算最近一次触发时间（只用于切分「本次用电」周期，不影响定时功能本身）。
enum PowerSchedule {

    /// 从已启用的定时任务中取「最近一次打开设备」和「最近一次关闭设备」的触发时间。
    static func latestHints(timers: [TimerTask], now: Date = Date()) -> PowerScheduleHints {
        var h = PowerScheduleHints()
        for t in timers where t.enabled {
            if !isSwitchTimer(t) { continue }
            let raw = t.raw
            let sch = raw.str("schedule")
            let type = raw.int("scheduleType", 1)
            guard let at = prevFireTime(schedule: sch, type: type, now: now) else { continue }
            if t.actOn {
                if at > h.lastOnAt { h.lastOnAt = at }
            } else {
                if at > h.lastOffAt { h.lastOffAt = at }
            }
        }
        return h
    }

    /// 定时任务是否作用于主开关（控制插座/开关/灯光类参数）；参数名缺失时保守地按开关处理
    private static func isSwitchTimer(_ t: TimerTask) -> Bool {
        let params = t.raw.arr("parameters")
        if let n = params.first?.str("name"), !n.isEmpty {
            return AijiaAPI.hasDedicatedSwitch(n)
        }
        return true
    }

    /// cron 字段匹配：支持 `*`、`?`、单值、逗号列表、a-b 区间；无法解析返回 false
    private static func matchField(_ token: String, _ value: Int) -> Bool {
        let t = token.trimmingCharacters(in: .whitespaces)
        if t.isEmpty || t == "*" || t == "?" { return true }
        if t.hasPrefix("*/") || t.hasPrefix("*") { return true }
        for part in t.components(separatedBy: ",") {
            let p = part.trimmingCharacters(in: .whitespaces)
            if p == "*" || p == "?" { return true }
            if let v = Int(p) {
                if v == value { return true }
                continue
            }
            let seg = p.components(separatedBy: "-")
            if seg.count == 2, let a = Int(seg[0]), let b = Int(seg[1]), value >= a, value <= b {
                return true
            }
        }
        return false
    }

    /// 计算 cron 在 now 之前最近一次触发的时间（Unix 秒），最多回溯 8 天；无法解析返回 nil。
    /// 字段：秒 分 时 日 月 周(1=周日 … 7=周六) [年]；scheduleType=2（倒计时）时第 4/5 字段为 日/月。
    static func prevFireTime(schedule: String, type: Int, now: Date) -> Double? {
        let f = schedule.components(separatedBy: " ").filter { !$0.isEmpty }
        guard f.count >= 6, let mi = Int(f[1]), let hh = Int(f[2]), hh >= 0, hh < 24, mi >= 0, mi < 60 else { return nil }
        let cal = Calendar.current
        let nowY = cal.component(.year, from: now)
        let nowM = cal.component(.month, from: now)
        let nowD = cal.component(.day, from: now)
        for offset in 0...8 {
            guard let base = cal.date(from: DateComponents(year: nowY, month: nowM, day: nowD, hour: 12)),
                  let d = cal.date(byAdding: .day, value: -offset, to: base) else { continue }
            let y = cal.component(.year, from: d)
            let mo = cal.component(.month, from: d)
            let da = cal.component(.day, from: d)
            let wd = cal.component(.weekday, from: d)
            guard let cand = cal.date(from: DateComponents(year: y, month: mo, day: da, hour: hh, minute: mi, second: 0)) else { continue }
            if cand > now { continue }
            if f.count >= 7, let yy = Int(f[6]), yy != y { continue }
            if type == 2 {
                guard let dm = Int(f[3]), let mm = Int(f[4]) else { continue }
                if dm != da || mm != mo { continue }
            } else {
                if !matchField(f[4], mo) { continue }
                if !matchField(f[3], da) { continue }
                if !matchField(f[5], wd) { continue }
            }
            return cand.timeIntervalSince1970
        }
        return nil
    }
}
