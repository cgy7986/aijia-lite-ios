package com.lcs.aijialite;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * 单台设备的用电统计（本地持久化，断电记忆），逐条对齐 iOS 版 PowerUsage / PowerUsageStore。
 *
 * 两种数据来源：
 * 1. 设备上报累计电量（powerConsumption / electricity_value 等）：直接采用设备读数；
 *    当读数回退（设备断电/插座关闭后计量清零）时，把清零前的读数记入 historyKwh，
 *    之后「累计用电」= historyKwh + 新读数，实现"断电后自动记忆，下次重新通电接着统计"。
 * 2. 设备只上报实时功率（power 或 volts×current）：按时间积分估算电量，每 3 秒采样一次，
 *    仅在 App 打开设备详情页时累计；插座关闭时把本次电量记入 historyKwh 并归零本次。
 * 所有数值按 deviceId 存入 SharedPreferences（aijia_power），App 重启、设备断电重连后都不丢失。
 */
class PowerUsage {
    /** 模式：0 无数据 / 1 设备上报累计电量(kWh) / 2 按实时功率积分估算 */
    int mode = 0;
    /** 历史累计：已结束的通电周期（含设备读数清零前记住的电量） */
    double historyKwh = 0;
    /** 本次/当前周期用电量 */
    double cycleKwh = 0;
    /** 上一次读取到的设备原始读数（kWh） */
    Double rawReadingKwh = null;
    /** 上一次实时功率（W） */
    double lastPowerW = 0;
    /** 上一次采样时间（Unix 秒） */
    double lastUpdate = 0;
    /** 最近一次检测到读数清零（断电/重启）的时间（Unix 秒） */
    double lastResetAt = 0;

    double totalKwh() {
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
        u.lastPowerW = getDouble(key("power", deviceId), 0);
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
        e.putLong(key("power", deviceId), Double.doubleToRawLongBits(u.lastPowerW));
        e.putLong(key("updated", deviceId), Double.doubleToRawLongBits(u.lastUpdate));
        e.putLong(key("reset", deviceId), Double.doubleToRawLongBits(u.lastResetAt));
        e.apply();
    }

    /**
     * 记录一次采样。
     *
     * @param electric 本次从设备参数解析出的电气读数
     * @param switchOn 主开关是否开启（null 表示未识别到开关参数）
     */
    PowerUsage record(String deviceId, AijiaRules.ElectricReading electric, Boolean switchOn) {
        PowerUsage u = load(deviceId);
        double now = System.currentTimeMillis() / 1000.0;
        double prevUpdate = u.lastUpdate;

        if (electric != null && electric.energyKwh != null) {
            double reading = electric.energyKwh.doubleValue();
            if (u.mode != 1) {
                // 首次使用设备读数（或从估算切换过来）：以当前读数为本次起点
                u.mode = 1;
                u.rawReadingKwh = Double.valueOf(reading);
                u.cycleKwh = reading;
            } else if (u.rawReadingKwh != null) {
                double last = u.rawReadingKwh.doubleValue();
                if (reading + 0.0005 < last) {
                    // 读数回退：设备断电或插座关闭导致计量清零 → 记住清零前读数，继续累计
                    u.historyKwh += last;
                    u.cycleKwh = reading;
                    u.lastResetAt = now;
                } else {
                    u.cycleKwh = reading;
                }
                u.rawReadingKwh = Double.valueOf(reading);
            } else {
                u.rawReadingKwh = Double.valueOf(reading);
                u.cycleKwh = reading;
            }
            Double p = electric.power != null ? electric.power : electric.effectivePowerW();
            if (p != null) u.lastPowerW = p.doubleValue();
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
            } else {
                if (prevUpdate > 0) {
                    double gap = now - prevUpdate;
                    double dt = Math.min(Math.max(0, gap), MAX_INTEGRATE_GAP);
                    u.cycleKwh += powerW * dt / 3600.0 / 1000.0;
                }
                u.lastPowerW = powerW;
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
}
