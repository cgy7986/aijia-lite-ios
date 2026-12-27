package com.lcs.aijialite;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Calendar;

/**
 * 单台设备的用电统计（本地持久化，断电记忆），逐条对齐 iOS 版 PowerUsage / PowerUsageStore。
 *
 * 语义（与用户预期一致）：
 * - 「累计用电」：设备上报的累计计量读数（powerConsumption 等）加上设备计量清零前记住的历史，
 *   持续累加、不清零；设备计数回退（整机断电/计量清零）时把清零前读数记入 historyKwh。
 * - 「本次用电」：自最近一次重新通电起消耗的电量 = 当前读数 − 通电时刻读数（sessionBaseKwh）。
 *   以下情况会开启新的一次通电周期：
 *   1. 观察到开关从「关闭」变为「开启」（断电期间无负载读数不变，所以基数准确）；
 *   2. 设备计量读数回退（整机断电重启，计量清零）；
 *   3. App 关闭期间错过了「断电→通电」，但设备的定时任务（如每晚 00:10 关、06:50 开）
 *      显示这段空档里发生过一次先关后开：以空档前最后一次采样为基准，按平均功率补算到
 *      定时关闭时刻，作为新周期起点读数。
 * - 设备只上报实时功率（power 或 volts×current）：按时间积分估算，插座关闭时本次并入累计并归零。
 * 所有数值按 deviceId 存入 SharedPreferences（aijia_power），App 重启、设备断电重连后都不丢失。
 */
class PowerUsage {
    /** 模式：0 无数据 / 1 设备上报累计电量(kWh) / 2 按实时功率积分估算 */
    int mode = 0;
    /** 历史累计：设备计量清零前记住的电量（模式 1）/ 已结束的通电周期（模式 2） */
    double historyKwh = 0;
    /** 本次/当前通电周期用电量（模式 1 = 当前读数 − sessionBaseKwh；模式 2 = 功率积分） */
    double cycleKwh = 0;
    /** 上一次读取到的设备原始读数（kWh） */
    Double rawReadingKwh = null;
    /** 当前通电周期的起点读数（最近一次重新通电/计量清零时刻的设备原始读数） */
    double sessionBaseKwh = 0;
    /** 是否已建立周期起点（用于识别旧版本数据迁移） */
    boolean hasSession = false;
    /** 最近一次重新通电（本次周期开始）的时间（Unix 秒） */
    double sessionStartAt = 0;
    /** 上一次看到的开关状态：-1 未知 / 0 关闭 / 1 开启 */
    int lastSwitchOn = -1;
    /** 上一次实时功率（W） */
    double lastPowerW = 0;
    /** 平滑后的平均功率（W），用于补算 App 关闭期间消耗的电量 */
    double avgPowerW = 0;
    /** 上一次采样时间（Unix 秒） */
    double lastUpdate = 0;
    /** 最近一次检测到周期重置（读数清零 / 重新通电）的时间（Unix 秒） */
    double lastResetAt = 0;

    /** 累计用电：模式 1 = 历史累计 + 设备当前累计读数（持续累加、不清零）；模式 2 = 历史 + 本次 */
    double totalKwh() {
        if (mode == 1) {
            return historyKwh + (rawReadingKwh != null ? rawReadingKwh.doubleValue() : 0);
        }
        return historyKwh + cycleKwh;
    }

    boolean hasData() {
        return mode != 0;
    }

    boolean isEstimated() {
        return mode == 2;
    }
}

class PowerUsageStore {

    private static final String PREFS = "aijia_power";
    /** 单次积分最大间隔（秒）：避免 App 后台很久再回来时把整段时间都按旧功率计入 */
    private static final double MAX_INTEGRATE_GAP = 120.0;

    private final SharedPreferences sp;

    PowerUsageStore(Context ctx) {
        sp = ctx.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    private String key(String field, String deviceId) {
        return "pu_" + field + "_" + deviceId;
    }

    private double getDouble(String k, double def) {
        if (!sp.contains(k)) return def;
        return Double.longBitsToDouble(sp.getLong(k, 0L));
    }

    PowerUsage load(String deviceId) {
        PowerUsage u = new PowerUsage();
        u.mode = sp.getInt(key("mode", deviceId), 0);
        u.historyKwh = getDouble(key("history", deviceId), 0);
        u.cycleKwh = getDouble(key("cycle", deviceId), 0);
        if (sp.contains(key("reading", deviceId))) {
            u.rawReadingKwh = Double.valueOf(getDouble(key("reading", deviceId), 0));
        }
        if (sp.contains(key("base", deviceId))) {
            u.sessionBaseKwh = getDouble(key("base", deviceId), 0);
            u.hasSession = true;
        }
        u.sessionStartAt = getDouble(key("sessstart", deviceId), 0);
        u.lastSwitchOn = sp.getInt(key("switch", deviceId), -1);
        u.lastPowerW = getDouble(key("power", deviceId), 0);
        u.avgPowerW = getDouble(key("avgpower", deviceId), 0);
        u.lastUpdate = getDouble(key("updated", deviceId), 0);
        u.lastResetAt = getDouble(key("reset", deviceId), 0);
        return u;
    }

    private void save(PowerUsage u, String deviceId) {
        SharedPreferences.Editor e = sp.edit();
        e.putInt(key("mode", deviceId), u.mode);
        e.putLong(key("history", deviceId), Double.doubleToRawLongBits(u.historyKwh));
        e.putLong(key("cycle", deviceId), Double.doubleToRawLongBits(u.cycleKwh));
        if (u.rawReadingKwh != null) {
            e.putLong(key("reading", deviceId), Double.doubleToRawLongBits(u.rawReadingKwh.doubleValue()));
        } else {
            e.remove(key("reading", deviceId));
        }
        if (u.hasSession) {
            e.putLong(key("base", deviceId), Double.doubleToRawLongBits(u.sessionBaseKwh));
        } else {
            e.remove(key("base", deviceId));
        }
        e.putLong(key("sessstart", deviceId), Double.doubleToRawLongBits(u.sessionStartAt));
        if (u.lastSwitchOn >= 0) {
            e.putInt(key("switch", deviceId), u.lastSwitchOn);
        } else {
            e.remove(key("switch", deviceId));
        }
        e.putLong(key("power", deviceId), Double.doubleToRawLongBits(u.lastPowerW));
        e.putLong(key("avgpower", deviceId), Double.doubleToRawLongBits(u.avgPowerW));
        e.putLong(key("updated", deviceId), Double.doubleToRawLongBits(u.lastUpdate));
        e.putLong(key("reset", deviceId), Double.doubleToRawLongBits(u.lastResetAt));
        e.apply();
    }

    /**
     * 记录一次采样。
     *
     * @param electric 本次从设备参数解析出的电气读数
     * @param switchOn 主开关是否开启（null 表示未识别到开关参数）
     * @param hints    {最近一次定时打开设备时间, 最近一次定时关闭设备时间}（Unix 秒），null 表示无
     */
    PowerUsage record(String deviceId, AijiaRules.ElectricReading electric, Boolean switchOn, double[] hints) {
        PowerUsage u = load(deviceId);
        double now = System.currentTimeMillis() / 1000.0;
        double prevUpdate = u.lastUpdate;
        double hintOn = (hints != null && hints.length > 1) ? hints[0] : 0;
        double hintOff = (hints != null && hints.length > 1) ? hints[1] : 0;

        if (electric != null && electric.energyKwh != null) {
            double reading = electric.energyKwh.doubleValue();
            Double p = electric.power != null ? electric.power : electric.effectivePowerW();
            if (p != null) {
                double pv = p.doubleValue();
                if (u.avgPowerW <= 0) u.avgPowerW = pv;
                else u.avgPowerW = u.avgPowerW * 0.8 + pv * 0.2;
                u.lastPowerW = pv;
            }
            if (u.mode != 1 || !u.hasSession || u.rawReadingKwh == null) {
                // 首次使用设备读数 / 从估算切换 / 旧版本升级迁移：读数即为累计起点，本次从 0 起统计
                u.mode = 1;
                u.rawReadingKwh = Double.valueOf(reading);
                u.sessionBaseKwh = reading;
                u.sessionStartAt = now;
                u.hasSession = true;
                u.cycleKwh = 0;
                if (switchOn != null) u.lastSwitchOn = switchOn.booleanValue() ? 1 : 0;
            } else {
                double last = u.rawReadingKwh.doubleValue();
                if (reading + 0.0005 < last) {
                    // 设备计量清零（整机断电重启/计量复位）：清零前读数记入累计历史，本次从新读数重新开始
                    u.historyKwh += last;
                    u.rawReadingKwh = Double.valueOf(reading);
                    u.sessionBaseKwh = reading;
                    u.sessionStartAt = now;
                    u.hasSession = true;
                    u.cycleKwh = 0;
                    u.lastResetAt = now;
                    if (switchOn != null) u.lastSwitchOn = switchOn.booleanValue() ? 1 : 0;
                } else {
                    u.rawReadingKwh = Double.valueOf(reading);
                    boolean newSession = false;
                    if (switchOn != null) {
                        int cur = switchOn.booleanValue() ? 1 : 0;
                        if (u.lastSwitchOn == 0 && cur == 1) {
                            // 观察到「关闭 → 开启」：重新通电，本次从当前读数重新统计
                            u.sessionBaseKwh = reading;
                            u.sessionStartAt = now;
                            newSession = true;
                        }
                        u.lastSwitchOn = cur;
                    }
                    // App 关闭期间错过了「断电 → 通电」：依据设备定时任务推断是否发生过一次先关后开
                    if (!newSession && prevUpdate > 0 && hintOn > prevUpdate && hintOff > prevUpdate
                            && hintOff < hintOn && hintOn > u.sessionStartAt) {
                        double gapHours = Math.max(0, hintOff - prevUpdate) / 3600.0;
                        double estBase = last + u.avgPowerW * gapHours / 1000.0;
                        u.sessionBaseKwh = Math.max(last, Math.min(reading, estBase));
                        u.sessionStartAt = hintOn;
                        newSession = true;
                    }
                    u.cycleKwh = Math.max(0, reading - u.sessionBaseKwh);
                }
            }
            u.lastUpdate = now;
        } else if (electric != null && electric.effectivePowerW() != null) {
            double powerW = electric.effectivePowerW().doubleValue();
            u.mode = 2;
            if (switchOn != null && !switchOn.booleanValue()) {
                // 插座已关闭：本次用电结束，记入历史累计，下次通电重新从 0 开始
                if (u.cycleKwh > 0) {
                    u.historyKwh += u.cycleKwh;
                    u.cycleKwh = 0;
                    u.lastResetAt = now;
                }
                u.lastPowerW = 0;
                u.lastSwitchOn = 0;
            } else {
                if (prevUpdate > 0) {
                    double gap = now - prevUpdate;
                    double dt = Math.min(Math.max(0, gap), MAX_INTEGRATE_GAP);
                    u.cycleKwh += powerW * dt / 3600.0 / 1000.0;
                }
                u.lastPowerW = powerW;
                if (switchOn != null) u.lastSwitchOn = switchOn.booleanValue() ? 1 : 0;
            }
            u.lastUpdate = now;
        } else {
            // 没有电气参数：只刷新时间，不动累计值
            u.lastUpdate = now;
        }

        save(u, deviceId);
        return u;
    }

    /** 设备离线或读取失败：冻结积分起点，离线期间不累计，也不清空已保存的数据 */
    void markOffline(String deviceId) {
        PowerUsage u = load(deviceId);
        if (u.mode != 2) return;
        u.lastUpdate = System.currentTimeMillis() / 1000.0;
        save(u, deviceId);
    }

    // ---------------- 定时任务 cron 推断（只用于切分「本次用电」周期） ----------------

    /**
     * 从已启用的定时任务中取「最近一次打开设备」与「最近一次关闭设备」的触发时间。
     *
     * @return {lastOnAt, lastOffAt}（Unix 秒），无则为 0
     */
    static double[] latestHints(JSONArray tasks) {
        double on = 0, off = 0;
        if (tasks == null || tasks.length() == 0) return new double[]{0, 0};
        long nowMs = System.currentTimeMillis();
        Calendar now = Calendar.getInstance();
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject t = tasks.optJSONObject(i);
            if (t == null) continue;
            if (t.optInt("status", 1) != 1) continue;
            JSONArray ps = t.optJSONArray("parameters");
            String pv = "";
            String pname = "";
            if (ps != null && ps.length() > 0) {
                JSONObject p0 = ps.optJSONObject(0);
                if (p0 != null) {
                    pv = p0.optString("value", "");
                    pname = p0.optString("name", "");
                }
            }
            if (!pname.isEmpty() && !AijiaRules.hasDedicatedSwitch(pname)) continue;
            if (!"0".equals(pv) && !"1".equals(pv)) continue;
            double at = prevFireTime(t.optString("schedule", ""), t.optInt("scheduleType", 1), now, nowMs);
            if (at <= 0) continue;
            if ("1".equals(pv)) {
                if (at > on) on = at;
            } else {
                if (at > off) off = at;
            }
        }
        return new double[]{on, off};
    }

    /** cron 字段匹配：支持 * ? 单值 逗号列表 a-b 区间；无法解析返回 false */
    static boolean matchField(String token, int value) {
        if (token == null) return false;
        String t = token.trim();
        if (t.isEmpty() || t.equals("*") || t.equals("?") || t.startsWith("*")) return true;
        for (String part : t.split(",")) {
            String p = part.trim();
            if (p.equals("*") || p.equals("?")) return true;
            try {
                if (Integer.parseInt(p) == value) return true;
                continue;
            } catch (Exception ignored) {}
            String[] seg = p.split("-");
            if (seg.length == 2) {
                try {
                    int a = Integer.parseInt(seg[0]);
                    int b = Integer.parseInt(seg[1]);
                    if (value >= a && value <= b) return true;
                } catch (Exception ignored) {}
            }
        }
        return false;
    }

    /**
     * 计算 cron 在 now 之前最近一次触发的时间（Unix 秒），最多回溯 8 天；无法解析返回 0。
     * 字段：秒 分 时 日 月 周(1=周日 … 7=周六) [年]；scheduleType=2（倒计时）时第 4/5 字段为 日/月。
     */
    static double prevFireTime(String schedule, int type, Calendar nowCal, long nowMs) {
        if (schedule == null) return 0;
        String[] f = schedule.trim().split("\\s+");
        if (f.length < 6) return 0;
        int mi, hh;
        try {
            mi = Integer.parseInt(f[1]);
            hh = Integer.parseInt(f[2]);
        } catch (Exception e) {
            return 0;
        }
        if (hh < 0 || hh > 23 || mi < 0 || mi > 59) return 0;
        int nowY = nowCal.get(Calendar.YEAR);
        int nowM = nowCal.get(Calendar.MONTH) + 1;
        int nowD = nowCal.get(Calendar.DAY_OF_MONTH);
        for (int off = 0; off <= 8; off++) {
            Calendar d = Calendar.getInstance();
            d.clear();
            d.set(nowY, nowM - 1, nowD, 12, 0, 0);
            d.add(Calendar.DAY_OF_MONTH, -off);
            int y = d.get(Calendar.YEAR);
            int mo = d.get(Calendar.MONTH) + 1;
            int da = d.get(Calendar.DAY_OF_MONTH);
            int wd = d.get(Calendar.DAY_OF_WEEK); // 1=周日 … 7=周六，与 cron 一致
            Calendar cand = Calendar.getInstance();
            cand.clear();
            cand.set(y, mo - 1, da, hh, mi, 0);
            long cms = cand.getTimeInMillis();
            if (cms > nowMs) continue;
            if (f.length >= 7) {
                try {
                    int yy = Integer.parseInt(f[6]);
                    if (yy != y) continue;
                } catch (Exception ignored) {}
            }
            if (type == 2) {
                int dm, mm;
                try {
                    dm = Integer.parseInt(f[3]);
                    mm = Integer.parseInt(f[4]);
                } catch (Exception e) {
                    continue;
                }
                if (dm != da || mm != mo) continue;
            } else {
                if (!matchField(f[4], mo)) continue;
                if (!matchField(f[3], da)) continue;
                if (!matchField(f[5], wd)) continue;
            }
            return cms / 1000.0;
        }
        return 0;
    }
}
