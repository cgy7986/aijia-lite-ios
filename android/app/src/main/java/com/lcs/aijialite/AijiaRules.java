package com.lcs.aijialite;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 参数识别与电气量解析规则，逐条对齐 iOS 版 AijiaAPI.swift（v1.2.2 / v1.2.3）。
 * 兼容更多插座/开关型号的命名：outletStatus / powerSwitch / powerStatus / switchStatus / switch_1 /
 * relay0 / pwr1 / pwCutMemory / childrenLock / signalLight 等；
 * 过压/过流/过载/过温等保护类参数一律只读（点开会被设备回退，不是可切换开关），不当电气读数。
 */
final class AijiaRules {

    private AijiaRules() {}

    static final int KIND_VOLTAGE = 1;
    static final int KIND_CURRENT = 2;
    static final int KIND_POWER = 3;
    static final int KIND_ENERGY = 4;

    /** 从设备参数里解析出的电气量（只读） */
    static class ElectricReading {
        Double voltage = null;    // V
        Double current = null;    // A
        Double power = null;      // W
        Double energyKwh = null;  // kWh（设备上报的累计/周期电量）

        String voltageParam = "";
        String currentParam = "";
        String powerParam = "";
        String energyParam = "";

        boolean hasAny() {
            return voltage != null || current != null || power != null || energyKwh != null;
        }

        boolean hasInstant() {
            return voltage != null || current != null || power != null;
        }

        /** 实时功率：优先用设备上报的功率，没有则用 电压 × 电流 估算 */
        Double effectivePowerW() {
            if (power != null) return power;
            if (voltage != null && current != null) return voltage * current;
            return null;
        }
    }

    /** parameters/get 解析结果：可控制项（已排序）、只读参数、电气读数 */
    static class Parsed {
        List<String[]> ctrls = new ArrayList<String[]>();  // {name, value, label}
        List<String[]> infos = new ArrayList<String[]>();  // {name, value}
        ElectricReading electric = new ElectricReading();
    }

    /** 去掉大小写、下划线、连字符和空白，便于匹配不同命名风格 */
    static String compactName(String name) {
        if (name == null) return "";
        return name.toLowerCase(Locale.ROOT)
                .replace("_", "").replace("-", "").replace(" ", "").replace("\t", "");
    }

    private static final Pattern NUM = Pattern.compile("[+-]?[0-9]+(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?");

    /** 从参数值中提取数值：兼容 "220.5"、"220.5V"、"0.35 A"、"1.23kWh" 等写法；返回 {数值, 单位} 或 null */
    static String[] parseNumber(String raw) {
        if (raw == null) return null;
        String s = raw.trim();
        if (s.isEmpty() || s.equals("--")) return null;
        Matcher m = NUM.matcher(s);
        if (!m.find()) return null;
        double v;
        try {
            v = Double.parseDouble(m.group());
        } catch (Exception e) {
            return null;
        }
        if (Double.isNaN(v) || Double.isInfinite(v)) return null;
        String unit = s.substring(m.end()).trim().toLowerCase(Locale.ROOT);
        return new String[]{String.valueOf(v), unit};
    }

    /** 电量统一换算成 kWh：Wh / electricity_hour|day|week|month / sub_electricity* 除以 1000 */
    static double energyToKwh(String name, double value, String unit) {
        String c = compactName(name);
        String u = unit == null ? "" : unit.toLowerCase(Locale.ROOT);
        if (c.contains("kwh") || u.contains("kwh") || u.equals("度")) return value;
        if (u.contains("wh")) return value / 1000.0;
        if (c.contains("hour") || c.contains("day") || c.contains("week") || c.contains("month")
                || c.startsWith("subelectricity")) {
            return value / 1000.0;
        }
        return value;
    }

    /** 是否带有明确的开关类参数名（用于判断裸名 power 是"功率"还是"电源开关"） */
    static boolean hasDedicatedSwitch(String name) {
        String c = compactName(name);
        if (c.equals("outletstatus") || c.equals("powerswitch") || c.equals("powerstatus")
                || c.equals("switchstatus") || c.equals("switch") || c.equals("onoff")) {
            return true;
        }
        for (String pre : new String[]{"switch", "outlet", "relay", "onoff", "plug", "socket", "pwr"}) {
            if (c.startsWith(pre)) return true;
        }
        return false;
    }

    /**
     * 保护类参数（只读）：实测这类计量插座只上报 overCurrentProtect / overVoltageProtect 占位参数（或阈值），
     * 写入 1 后设备会自动回退；第三方插件也只为博联 SP5F-CNA 开放保护实体。
     * 因此不当作电压/电流/功率读数，也不生成控制卡片，只在「设备信息」里保留原始值。
     */
    static boolean isProtectLike(String c) {
        return c.contains("protect") || c.startsWith("overcurrent") || c.startsWith("overvoltage")
                || c.startsWith("overload") || c.startsWith("overtemp") || c.startsWith("overheat");
    }

    /** 尝试把参数识别为电气读数；不是电气参数返回 null；是则返回 {kind(Integer), value(Double), paramName(String)} */
    static Object[] electricKindOf(String name, String value, boolean dedicatedSwitch) {
        String c = compactName(name);
        if (c.isEmpty()) return null;
        // 保护类参数只读：不当作电压/电流/功率读数，避免 overVoltageProtect=0 被误识别为 0V
        if (isProtectLike(c)) return null;
        String[] parsed = parseNumber(value);
        if (parsed == null) return null;
        double v = Double.parseDouble(parsed[0]);
        String unit = parsed[1];
        String rawTrim = value == null ? "" : value.trim();
        boolean binary = rawTrim.equals("0") || rawTrim.equals("1");

        // 1) 累计/周期电量
        boolean explicitEnergy = c.contains("powerconsumption") || c.contains("electricity") || c.contains("kwh")
                || c.contains("用电量") || c.contains("电量") || c.contains("电能") || c.contains("能耗")
                || ((c.contains("energy") || c.equals("elec")) && !binary);
        if (explicitEnergy) {
            return new Object[]{Integer.valueOf(KIND_ENERGY), Double.valueOf(energyToKwh(name, v, unit)), name};
        }
        // 2) 电压
        if (c.contains("volts") || c.contains("voltage") || c.contains("volt") || c.contains("电压")) {
            if (binary && (c.contains("protect") || c.contains("status"))) return null;
            return new Object[]{Integer.valueOf(KIND_VOLTAGE), Double.valueOf(v), name};
        }
        // 3) 电流（排除 overCurrentProtect / currentProtect 等保护开关）
        if ((c.contains("current") || c.equals("amp") || c.equals("amps") || c.contains("ampere") || c.contains("电流"))
                && !c.contains("protect") && !c.contains("overcurrent")) {
            return new Object[]{Integer.valueOf(KIND_CURRENT), Double.valueOf(v), name};
        }
        // 4) 功率（排除 powerSwitch / powerStatus / powerConsumption / pwCutMemory 等）
        boolean powerName = c.equals("power") || c.equals("watts") || c.equals("watt") || c.equals("realpower")
                || c.equals("activepower") || c.contains("powerw") || c.contains("subpower")
                || c.contains("instantpower") || c.contains("功率");
        boolean excluded = c.contains("consumption") || c.contains("switch") || c.contains("status")
                || c.contains("protect") || c.contains("save") || c.contains("memory") || c.contains("onoff");
        if (powerName && !excluded) {
            // 旧设备没有专门开关参数、且 power 取值只有 0/1 时，按原安卓版逻辑当"电源"开关处理
            if (c.equals("power") && binary && !dedicatedSwitch && unit.isEmpty() && rawTrim.length() == 1) return null;
            return new Object[]{Integer.valueOf(KIND_POWER), Double.valueOf(v), name};
        }
        return null;
    }

    static boolean isControlParam(String name, String value) {
        String c = compactName(name);
        if (c.equals("childlock") || c.equals("childrenlock")) return true;
        if (c.equals("outletstatus") || c.equals("powerswitch") || c.equals("powerstatus") || c.equals("switchstatus")) return true;
        if (c.equals("signallight") || c.equals("switched") || c.equals("pwcutmemory")
                || c.equals("powercutmemory") || c.equals("poweroffmemory")) return true;
        // 保护类参数只读：不再生成控制卡片
        if (isProtectLike(c)) return false;
        for (String pre : new String[]{"switch", "outlet", "relay", "onoff", "plug", "socket", "pwr", "light"}) {
            if (c.startsWith(pre)) return true;
        }
        if (c.startsWith("power")) {
            if (c.contains("switch") || c.contains("status") || c.contains("memory")) return true;
            if (c.startsWith("poweron") || c.startsWith("poweroff")) return "0".equals(value) || "1".equals(value);
            return "0".equals(value) || "1".equals(value);
        }
        return "0".equals(value) || "1".equals(value);
    }

    private static String[] splitTrailingDigits(String s) {
        int i = s.length();
        while (i > 0) {
            char ch = s.charAt(i - 1);
            if (ch >= '0' && ch <= '9') i--;
            else break;
        }
        return new String[]{s.substring(0, i), s.substring(i)};
    }

    private static String trimIndex(String digits) {
        String s = digits;
        while (s.length() > 1 && s.startsWith("0")) s = s.substring(1);
        return s;
    }

    static String labelFor(String name) {
        String c = compactName(name);
        if (c.equals("childlock") || c.equals("childrenlock")) return "童锁";
        if (c.equals("outletstatus")) return "插座";
        if (c.equals("powerswitch")) return "开关";
        if (c.equals("powerstatus") || c.equals("power")) return "电源";
        if (c.equals("switchstatus") || c.equals("switch") || c.equals("onoff") || c.equals("onoffstatus") || c.equals("switch1")) return "开关";
        if (c.equals("signallight") || c.equals("switchled") || c.equals("led") || c.equals("energy")) return "指示灯";
        if (c.equals("pwcutmemory") || c.equals("powercutmemory") || c.equals("poweroffmemory")) return "断电记忆";

        // 带编号的多路开关/插座：switch_1 / switch1 / relay0 / pwr1 / outletStatus1 / powerSwitch2 ...
        String[] sd = splitTrailingDigits(c);
        String base = sd[0], digits = sd[1];
        if (!digits.isEmpty()) {
            if (base.equals("relay") || base.equals("relaystatus")) {
                try {
                    return "开关 " + (Integer.parseInt(digits) + 1);
                } catch (Exception ignored) {}
            }
            for (String pre : new String[]{"outletstatus", "outlet", "socketstatus", "socket", "plugstatus", "plug"}) {
                if (base.equals(pre)) return "插座 " + trimIndex(digits);
            }
            for (String pre : new String[]{"powerswitch", "switchstatus", "switch", "onoffstatus", "onoff", "pwr", "pwrstatus"}) {
                if (base.equals(pre)) return "开关 " + trimIndex(digits);
            }
            for (String pre : new String[]{"light", "lightstatus", "lamp", "led"}) {
                if (base.equals(pre)) return "灯光 " + trimIndex(digits);
            }
        }
        if (c.startsWith("switch")) return "开关 " + (name.length() > 6 ? name.substring(6) : "");
        return name;
    }

    static boolean isSwitchLabel(String label) {
        if (label.equals("插座") || label.equals("电源") || label.equals("开关") || label.equals("灯光")) return true;
        return label.startsWith("开关") || label.startsWith("插座") || label.startsWith("灯光");
    }

    static int ctrlRank(String label) {
        if (label.equals("童锁")) return 90;
        if (label.equals("插座") || label.startsWith("插座")) return 0;
        if (label.equals("开关") || label.startsWith("开关")) return 1;
        if (label.equals("电源")) return 2;
        if (label.equals("灯光") || label.startsWith("灯光") || label.equals("指示灯")) return 20;
        if (label.equals("断电记忆")) return 40;
        return 50;
    }

    /** 多个电量参数同时存在时（powerConsumption / electricity_day / electricity_month ...）的取舍优先级 */
    static int energyPriority(String name) {
        String c = compactName(name);
        if (c.contains("powerconsumption")) return 0;
        if (c.contains("electricityvalue") || c.equals("electricity") || c.equals("elec")) return 1;
        if (c.contains("kwh") || c.contains("total")) return 2;
        if (c.contains("electricity") || c.contains("energy") || c.contains("电量")) return 5;
        return 10;
    }

    /** 把 parameters/get 返回的 parameters 拆成：可控制项（已排序）、只读参数、电气读数 */
    static Parsed parseParams(JSONArray params) {
        Parsed out = new Parsed();
        List<String[]> names = new ArrayList<String[]>();
        if (params != null) {
            for (int i = 0; i < params.length(); i++) {
                JSONObject p = params.optJSONObject(i);
                if (p == null) continue;
                String n = p.optString("name");
                if (n == null || n.isEmpty()) continue;
                names.add(new String[]{n, p.optString("value")});
            }
        }
        boolean dedicated = false;
        for (int i = 0; i < names.size(); i++) {
            if (hasDedicatedSwitch(names.get(i)[0])) {
                dedicated = true;
                break;
            }
        }

        final List<Object[]> energyCandidates = new ArrayList<Object[]>();
        for (int i = 0; i < names.size(); i++) {
            String n = names.get(i)[0];
            String v = names.get(i)[1];
            Object[] e = electricKindOf(n, v, dedicated);
            if (e != null) {
                int kind = ((Integer) e[0]).intValue();
                double val = ((Double) e[1]).doubleValue();
                if (kind == KIND_VOLTAGE) {
                    if (out.electric.voltage == null) {
                        out.electric.voltage = Double.valueOf(val);
                        out.electric.voltageParam = n;
                    }
                } else if (kind == KIND_CURRENT) {
                    if (out.electric.current == null) {
                        out.electric.current = Double.valueOf(val);
                        out.electric.currentParam = n;
                    }
                } else if (kind == KIND_POWER) {
                    if (out.electric.power == null) {
                        out.electric.power = Double.valueOf(val);
                        out.electric.powerParam = n;
                    }
                } else if (kind == KIND_ENERGY) {
                    energyCandidates.add(new Object[]{Integer.valueOf(energyPriority(n)), Double.valueOf(val), n});
                }
                // 电气参数同时保留在只读列表里（设备信息弹窗可看到原始名称与数值）
                out.infos.add(new String[]{n, v});
                continue;
            }
            if (isControlParam(n, v)) {
                out.ctrls.add(new String[]{n, v, labelFor(n)});
            } else {
                out.infos.add(new String[]{n, v});
            }
        }
        Collections.sort(energyCandidates, new Comparator<Object[]>() {
            public int compare(Object[] a, Object[] b) {
                int pa = ((Integer) a[0]).intValue();
                int pb = ((Integer) b[0]).intValue();
                if (pa != pb) return pa - pb;
                return ((String) a[2]).compareTo((String) b[2]);
            }
        });
        if (!energyCandidates.isEmpty()) {
            Object[] best = energyCandidates.get(0);
            out.electric.energyKwh = (Double) best[1];
            out.electric.energyParam = (String) best[2];
        }
        Collections.sort(out.ctrls, new Comparator<String[]>() {
            public int compare(String[] a, String[] b) {
                int ra = ctrlRank(a[2]);
                int rb = ctrlRank(b[2]);
                if (ra != rb) return ra - rb;
                return a[2].compareTo(b[2]);
            }
        });
        return out;
    }
}
