package com.lcs.aijialite;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.os.Bundle;
import android.text.InputFilter;
import android.text.InputType;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import javax.crypto.Cipher;
import javax.crypto.spec.SecretKeySpec;

public class MainActivity extends Activity {

    static final String BASE = "https://andlink.komect.com:443";
    static final String LOGIN = "https://base.hjq.komect.com";
    static final String UA = "UniApp;HjqAppCategory/Phone";
    static final String VER = "9.7.0";

    static final int C_BG = 0xFF2E7CF0;
    static final int C_BG_DARK = 0xFF2266D6;
    static final int C_CARD = 0xFFFFFFFF;
    static final int C_TEXT = 0xFF1B2430;
    static final int C_SUB = 0xFF7C828C;
    static final int C_LINE = 0xFFECEEF2;
    static final int C_PRIMARY = 0xFF2E7CF0;
    static final int C_GREEN = 0xFF2EAD6B;
    static final int C_RED = 0xFFE05555;
    static final int C_ORANGE = 0xFFF2784B;

    FrameLayout rootFrame, overlayHost;
    TextView toastView;
    LinearLayout rootBox, contentBox, loginCard, deviceBox, timerBox, listHeader;
    LinearLayout pwdBox, smsBox;
    TextView tvLogout, tabPwd, tabSms;
    View tabPwdLine, tabSmsLine;
    EditText etPhone, etPwd, etCode;
    SharedPreferences sp;
    ExecutorService ex = Executors.newSingleThreadExecutor();
    android.os.Handler handler = new android.os.Handler(android.os.Looper.getMainLooper());
    Runnable toastHide;

    String jsessionid = "";
    String apiKey = "";
    String passId = "";
    String phone = "";
    int loginMode = 0;
    long lastClick = 0;

    JSONArray devices = new JSONArray();
    boolean inDevicePage = false;
    boolean onlySocketSwitch = false;
    TextView filterBtn;
    String curId = "";
    String curName = "";
    boolean curOnline = false;
    boolean loadedParams = false;
    List<String[]> curCtrls = new ArrayList<String[]>();
    List<String[]> curInfos = new ArrayList<String[]>();
    AijiaRules.ElectricReading curElectric = new AijiaRules.ElectricReading();
    PowerUsage curUsage = new PowerUsage();
    PowerUsageStore usageStore;
    /** 当前设备最近一次拉取到的定时任务（用于推断 App 关闭期间错过的断电→通电） */
    volatile JSONArray curTimerTasks = null;
    LinearLayout controlsBox;
    // 用电统计卡片视图（电压 / 电流 / 功率 / 本次与累计用电）
    TextView usageSource, usageV, usageC, usageP, usageCycle, usageTotal, usageEmpty, usageNote;
    LinearLayout usageMetricsBox, usageEnergyBox;
    View usageSep;
    TextView onlineLabel, detailTitle;
    Runnable refreshRunnable;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        try {
            if (getActionBar() != null) getActionBar().hide();
            getWindow().setStatusBarColor(C_BG);
            getWindow().getDecorView().setSystemUiVisibility(0);
        } catch (Throwable ignored) {}
        sp = getSharedPreferences("hjq", 0);
        usageStore = new PowerUsageStore(this);
        phone = sp.getString("phone", "");
        jsessionid = sp.getString("jsessionid", "");
        apiKey = sp.getString("apikey", "");
        passId = sp.getString("passid", "");

        rootFrame = new FrameLayout(this);
        rootFrame.setBackgroundColor(C_BG);
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(C_BG);
        sv.setFillViewport(true);
        rootBox = new LinearLayout(this);
        rootBox.setOrientation(LinearLayout.VERTICAL);
        sv.addView(rootBox, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        rootFrame.addView(sv, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        overlayHost = new FrameLayout(this);
        overlayHost.setVisibility(View.GONE);
        overlayHost.setClickable(true);
        rootFrame.addView(overlayHost, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        toastView = new TextView(this);
        toastView.setTextSize(13);
        toastView.setTextColor(Color.WHITE);
        toastView.setBackground(round(0xE6222427, 18));
        toastView.setPadding(dp(16), dp(9), dp(16), dp(9));
        toastView.setVisibility(View.GONE);
        FrameLayout.LayoutParams tlp = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        tlp.bottomMargin = dp(48);
        rootFrame.addView(toastView, tlp);

        setContentView(rootFrame);

        buildTopBar();
        buildLoginCard();
        buildDeviceBox();
        buildFooter();
        refreshUiState();
        if (!apiKey.isEmpty()) {
            refreshDevices();
        }
    }

    int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }

    GradientDrawable round(int color, float radiusDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp((int) radiusDp));
        return g;
    }

    GradientDrawable roundStroke(int color, float radiusDp, int strokeColor, int strokeDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp((int) radiusDp));
        g.setStroke(dp(strokeDp), strokeColor);
        return g;
    }

    void rippleBg(View v, int color, float radiusDp) {
        GradientDrawable g = round(color, radiusDp);
        v.setBackground(new RippleDrawable(ColorStateList.valueOf(0x1F000000), g, null));
    }

    void rippleOutline(View v, int color, float radiusDp, int strokeColor) {
        GradientDrawable g = roundStroke(color, radiusDp, strokeColor, 1);
        v.setBackground(new RippleDrawable(ColorStateList.valueOf(0x1F000000), g, null));
    }

    // ---------------- line icons (canvas drawn, no emoji) ----------------

    static class IconView extends View {
        int type;
        int color;
        Paint p;

        IconView(Context c, int type, int color) {
            super(c);
            this.type = type;
            this.color = color;
            p = new Paint(Paint.ANTI_ALIAS_FLAG);
            p.setColor(color);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeCap(Paint.Cap.ROUND);
            p.setStrokeJoin(Paint.Join.ROUND);
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight();
            float s = Math.min(w, h);
            float ox = (w - s) / 2f, oy = (h - s) / 2f;
            p.setStrokeWidth(s * 0.085f);
            float cx = ox + s / 2f, cy = oy + s / 2f;
            if (type == 0) { // power
                RectF r = new RectF(ox + s * 0.2f, oy + s * 0.22f, ox + s * 0.8f, oy + s * 0.82f);
                c.drawArc(r, -55, 290, false, p);
                c.drawLine(cx, oy + s * 0.14f, cx, oy + s * 0.48f, p);
            } else if (type == 1) { // lock
                RectF body = new RectF(ox + s * 0.24f, oy + s * 0.46f, ox + s * 0.76f, oy + s * 0.86f);
                c.drawRoundRect(body, s * 0.08f, s * 0.08f, p);
                RectF sh = new RectF(ox + s * 0.34f, oy + s * 0.16f, ox + s * 0.66f, oy + s * 0.56f);
                c.drawArc(sh, 180, 180, false, p);
                c.drawLine(ox + s * 0.34f, oy + s * 0.36f, ox + s * 0.34f, oy + s * 0.46f, p);
                c.drawLine(ox + s * 0.66f, oy + s * 0.36f, ox + s * 0.66f, oy + s * 0.46f, p);
            } else if (type == 2) { // plug
                RectF body = new RectF(ox + s * 0.26f, oy + s * 0.30f, ox + s * 0.74f, oy + s * 0.72f);
                c.drawRoundRect(body, s * 0.12f, s * 0.12f, p);
                c.drawLine(ox + s * 0.40f, oy + s * 0.30f, ox + s * 0.40f, oy + s * 0.12f, p);
                c.drawLine(ox + s * 0.60f, oy + s * 0.30f, ox + s * 0.60f, oy + s * 0.12f, p);
                c.drawLine(cx, oy + s * 0.72f, cx, oy + s * 0.90f, p);
            } else if (type == 3) { // back <
                c.drawLine(ox + s * 0.62f, oy + s * 0.24f, ox + s * 0.36f, oy + s * 0.5f, p);
                c.drawLine(ox + s * 0.36f, oy + s * 0.5f, ox + s * 0.62f, oy + s * 0.76f, p);
            } else if (type == 4) { // chevron >
                c.drawLine(ox + s * 0.38f, oy + s * 0.24f, ox + s * 0.64f, oy + s * 0.5f, p);
                c.drawLine(ox + s * 0.64f, oy + s * 0.5f, ox + s * 0.38f, oy + s * 0.76f, p);
            } else if (type == 5) { // refresh
                RectF r = new RectF(ox + s * 0.2f, oy + s * 0.2f, ox + s * 0.8f, oy + s * 0.8f);
                c.drawArc(r, -70, 300, false, p);
                c.drawLine(ox + s * 0.66f, oy + s * 0.16f, ox + s * 0.74f, oy + s * 0.32f, p);
                c.drawLine(ox + s * 0.74f, oy + s * 0.32f, ox + s * 0.57f, oy + s * 0.34f, p);
            } else if (type == 6) { // plus
                c.drawLine(ox + s * 0.2f, cy, ox + s * 0.8f, cy, p);
                c.drawLine(cx, oy + s * 0.2f, cx, oy + s * 0.8f, p);
            } else if (type == 7) { // clock
                RectF r = new RectF(ox + s * 0.18f, oy + s * 0.18f, ox + s * 0.82f, oy + s * 0.82f);
                c.drawOval(r, p);
                c.drawLine(cx, cy, cx, oy + s * 0.32f, p);
                c.drawLine(cx, cy, ox + s * 0.68f, cy + s * 0.1f, p);
            } else if (type == 8) { // delete x
                c.drawLine(ox + s * 0.28f, oy + s * 0.28f, ox + s * 0.72f, oy + s * 0.72f, p);
                c.drawLine(ox + s * 0.72f, oy + s * 0.28f, ox + s * 0.28f, oy + s * 0.72f, p);
            }
        }
    }

    View icon(int type, int color, int sizeDp) {
        IconView v = new IconView(this, type, color);
        v.setLayoutParams(new LinearLayout.LayoutParams(dp(sizeDp), dp(sizeDp)));
        return v;
    }

    // ---------------- widgets ----------------

    View divider() {
        View v = new View(this);
        v.setBackgroundColor(C_LINE);
        v.setLayoutParams(new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1)));
        return v;
    }

    TextView textButton(String text, int color, int sizeSp) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(sizeSp);
        t.setTextColor(color);
        t.setPadding(dp(10), dp(8), dp(10), dp(8));
        t.setClickable(true);
        t.setBackground(new RippleDrawable(ColorStateList.valueOf(0x14000000), null, null));
        return t;
    }

    TextView solidButton(String text) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(15);
        t.setGravity(Gravity.CENTER);
        t.setTextColor(Color.WHITE);
        t.setTypeface(Typeface.DEFAULT_BOLD);
        t.setPadding(dp(16), dp(11), dp(16), dp(11));
        rippleBg(t, C_PRIMARY, 8);
        t.setClickable(true);
        return t;
    }

    TextView outlineButton(String text) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(14);
        t.setGravity(Gravity.CENTER);
        t.setTextColor(C_PRIMARY);
        t.setPadding(dp(14), dp(9), dp(14), dp(9));
        rippleOutline(t, C_CARD, 8, C_LINE);
        t.setClickable(true);
        return t;
    }

    TextView segButton(String text, boolean active) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(14);
        t.setGravity(Gravity.CENTER);
        t.setPadding(dp(10), dp(9), dp(10), dp(9));
        t.setClickable(true);
        styleSeg(t, active);
        return t;
    }

    void styleSeg(TextView t, boolean active) {
        if (active) {
            rippleBg(t, C_PRIMARY, 8);
            t.setTextColor(Color.WHITE);
            t.setTypeface(Typeface.DEFAULT_BOLD);
        } else {
            rippleOutline(t, C_CARD, 8, C_LINE);
            t.setTextColor(C_TEXT);
            t.setTypeface(Typeface.DEFAULT);
        }
    }

    LinearLayout panel() {
        LinearLayout p = new LinearLayout(this);
        p.setOrientation(LinearLayout.VERTICAL);
        p.setBackground(round(C_CARD, 14));
        return p;
    }

    EditText field(String hint, int inputType) {
        EditText e = new EditText(this);
        e.setHint(hint);
        e.setInputType(inputType);
        e.setTextSize(15);
        e.setTextColor(C_TEXT);
        e.setHintTextColor(0xFFA9AFB8);
        e.setBackground(roundStroke(0xFFF5F7FB, 8, C_LINE, 1));
        e.setPadding(dp(12), dp(11), dp(12), dp(11));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(10);
        e.setLayoutParams(lp);
        return e;
    }

    TextView smallLabel(String text) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(12);
        t.setTextColor(C_SUB);
        t.setPadding(0, dp(12), 0, dp(6));
        return t;
    }

    // ---------------- toast / modal ----------------

    void toast(final String s) {
        runOnUiThread(new Runnable() {
            public void run() {
                toastView.setText(s);
                toastView.setVisibility(View.VISIBLE);
                toastView.setAlpha(1f);
                if (toastHide != null) handler.removeCallbacks(toastHide);
                toastHide = new Runnable() {
                    public void run() {
                        toastView.setVisibility(View.GONE);
                    }
                };
                handler.postDelayed(toastHide, 2200);
            }
        });
    }

    void status(final String s) { toast(s); }

    void showModal(String title, View content, String negText, String posText, final Runnable onPos) {
        overlayHost.removeAllViews();
        overlayHost.setVisibility(View.VISIBLE);
        overlayHost.setBackgroundColor(0x99000000);

        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setBackground(round(C_CARD, 12));
        panel.setClickable(true);
        panel.setPadding(dp(18), dp(16), dp(18), dp(10));

        if (title != null) {
            TextView t = new TextView(this);
            t.setText(title);
            t.setTextSize(16);
            t.setTypeface(Typeface.DEFAULT_BOLD);
            t.setTextColor(C_TEXT);
            t.setPadding(0, 0, 0, dp(6));
            panel.addView(t);
        }
        panel.addView(content);

        LinearLayout btnRow = new LinearLayout(this);
        btnRow.setOrientation(LinearLayout.HORIZONTAL);
        btnRow.setGravity(Gravity.END);
        btnRow.setPadding(0, dp(8), 0, 0);
        if (negText != null) {
            TextView neg = textButton(negText, C_SUB, 14);
            neg.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) { dismissModal(); }
            });
            btnRow.addView(neg);
        }
        if (posText != null) {
            TextView pos = textButton(posText, C_PRIMARY, 14);
            pos.setTypeface(Typeface.DEFAULT_BOLD);
            pos.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    dismissModal();
                    if (onPos != null) onPos.run();
                }
            });
            btnRow.addView(pos);
        }
        panel.addView(btnRow);

        FrameLayout.LayoutParams plp = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER);
        plp.setMargins(dp(22), 0, dp(22), 0);
        overlayHost.addView(panel, plp);
    }

    void dismissModal() {
        overlayHost.removeAllViews();
        overlayHost.setVisibility(View.GONE);
    }

    boolean clickOk() {
        long now = System.currentTimeMillis();
        if (now - lastClick < 700) return false;
        lastClick = now;
        return true;
    }

    // ---------------- layout ----------------

    void buildTopBar() {
        LinearLayout bar = new LinearLayout(this);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(18), dp(14), dp(10), dp(6));
        TextView title = new TextView(this);
        title.setText("爱家");
        title.setTextSize(22);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(Color.WHITE);
        title.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        bar.addView(title);
        tvLogout = textButton("退出", 0xCCFFFFFF, 14);
        tvLogout.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                if (!clickOk()) return;
                logout();
            }
        });
        bar.addView(tvLogout);
        rootBox.addView(bar);
    }

    void buildLoginCard() {
        loginCard = new LinearLayout(this);
        loginCard.setOrientation(LinearLayout.VERTICAL);
        loginCard.setBackground(round(C_CARD, 14));
        loginCard.setPadding(dp(16), dp(4), dp(16), dp(18));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.setMargins(dp(16), dp(10), dp(16), 0);
        loginCard.setLayoutParams(lp);

        LinearLayout tabs = new LinearLayout(this);
        tabs.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout tab1 = new LinearLayout(this);
        tab1.setOrientation(LinearLayout.VERTICAL);
        tab1.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        tabPwd = new TextView(this);
        tabPwd.setText("密码登录");
        tabPwd.setTextSize(15);
        tabPwd.setGravity(Gravity.CENTER);
        tabPwd.setPadding(0, dp(14), 0, dp(10));
        tabPwd.setClickable(true);
        tab1.addView(tabPwd);
        tabPwdLine = new View(this);
        tabPwdLine.setBackgroundColor(C_PRIMARY);
        tabPwdLine.setLayoutParams(new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(2)));
        tab1.addView(tabPwdLine);
        tabs.addView(tab1);

        LinearLayout tab2 = new LinearLayout(this);
        tab2.setOrientation(LinearLayout.VERTICAL);
        tab2.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        tabSms = new TextView(this);
        tabSms.setText("验证码登录");
        tabSms.setTextSize(15);
        tabSms.setGravity(Gravity.CENTER);
        tabSms.setPadding(0, dp(14), 0, dp(10));
        tabSms.setClickable(true);
        tab2.addView(tabSms);
        tabSmsLine = new View(this);
        tabSmsLine.setBackgroundColor(C_PRIMARY);
        tabSmsLine.setLayoutParams(new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(2)));
        tab2.addView(tabSmsLine);
        tabs.addView(tab2);
        loginCard.addView(tabs);
        loginCard.addView(divider());

        tabPwd.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { setLoginMode(0); }
        });
        tabSms.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { setLoginMode(1); }
        });

        etPhone = field("手机号", InputType.TYPE_CLASS_PHONE);
        etPhone.setText(phone);
        loginCard.addView(etPhone);

        pwdBox = new LinearLayout(this);
        pwdBox.setOrientation(LinearLayout.VERTICAL);
        etPwd = field("登录密码", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        pwdBox.addView(etPwd);
        TextView btnLogin = solidButton("登录");
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        blp.topMargin = dp(16);
        btnLogin.setLayoutParams(blp);
        btnLogin.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { doPasswdLogin(); }
        });
        pwdBox.addView(btnLogin);
        loginCard.addView(pwdBox);

        smsBox = new LinearLayout(this);
        smsBox.setOrientation(LinearLayout.VERTICAL);
        LinearLayout smsRow = new LinearLayout(this);
        smsRow.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        slp.topMargin = dp(10);
        smsRow.setLayoutParams(slp);
        etCode = field("短信验证码", InputType.TYPE_CLASS_NUMBER);
        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        clp.topMargin = 0;
        etCode.setLayoutParams(clp);
        smsRow.addView(etCode);
        TextView btnCode = outlineButton("获取验证码");
        LinearLayout.LayoutParams cblp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        cblp.leftMargin = dp(8);
        btnCode.setLayoutParams(cblp);
        btnCode.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { doSms(); }
        });
        smsRow.addView(btnCode);
        smsBox.addView(smsRow);
        TextView btnSmsLogin = solidButton("登录");
        LinearLayout.LayoutParams sblp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        sblp.topMargin = dp(16);
        btnSmsLogin.setLayoutParams(sblp);
        btnSmsLogin.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { doSms(); }
        });
        smsBox.addView(btnSmsLogin);
        loginCard.addView(smsBox);

        setLoginMode(0);
        rootBox.addView(loginCard);
    }

    void setLoginMode(int m) {
        loginMode = m;
        tabPwd.setTextColor(m == 0 ? C_TEXT : C_SUB);
        tabPwd.setTypeface(m == 0 ? Typeface.DEFAULT_BOLD : Typeface.DEFAULT);
        tabSms.setTextColor(m == 1 ? C_TEXT : C_SUB);
        tabSms.setTypeface(m == 1 ? Typeface.DEFAULT_BOLD : Typeface.DEFAULT);
        tabPwdLine.setVisibility(m == 0 ? View.VISIBLE : View.INVISIBLE);
        tabSmsLine.setVisibility(m == 1 ? View.VISIBLE : View.INVISIBLE);
        pwdBox.setVisibility(m == 0 ? View.VISIBLE : View.GONE);
        smsBox.setVisibility(m == 1 ? View.VISIBLE : View.GONE);
    }

    void buildFooter() {
        TextView footer = new TextView(this);
        footer.setText("免责声明：本软件为个人学习交流项目，与移动爱家官方无关；使用本软件产生的任何后果由使用者自行承担。\n原作者微信：duiin66 · 原项目：github.com/qiquhao/aijia-lite\nAndroid 移植版（非官方）");
        footer.setTextSize(11);
        footer.setTextColor(0xB3FFFFFF);
        footer.setGravity(Gravity.CENTER);
        footer.setLineSpacing(dp(3), 1f);
        footer.setPadding(dp(24), dp(18), dp(24), dp(24));
        rootBox.addView(footer);
    }

    void buildDeviceBox() {
        contentBox = new LinearLayout(this);
        contentBox.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.setMargins(dp(16), dp(8), dp(16), dp(24));
        contentBox.setLayoutParams(lp);
        rootBox.addView(contentBox);

        listHeader = new LinearLayout(this);
        listHeader.setOrientation(LinearLayout.HORIZONTAL);
        listHeader.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = new TextView(this);
        t.setText("我的设备");
        t.setTextSize(15);
        t.setTypeface(Typeface.DEFAULT_BOLD);
        t.setTextColor(Color.WHITE);
        t.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        listHeader.addView(t);
        filterBtn = textButton("全部设备", 0xE6FFFFFF, 12);
        filterBtn.setPadding(dp(8), dp(8), dp(8), dp(8));
        filterBtn.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                if (!clickOk()) return;
                onlySocketSwitch = !onlySocketSwitch;
                styleFilterButton();
                renderDevices();
            }
        });
        styleFilterButton();
        listHeader.addView(filterBtn);
        TextView refresh = textButton("刷新", 0xE6FFFFFF, 13);
        refresh.setPadding(dp(8), dp(8), dp(8), dp(8));
        refresh.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                if (!clickOk()) return;
                refreshDevices();
            }
        });
        listHeader.addView(refresh);
        contentBox.addView(listHeader);

        deviceBox = new LinearLayout(this);
        deviceBox.setOrientation(LinearLayout.VERTICAL);
        contentBox.addView(deviceBox);
    }

    /** 设备列表筛选按钮样式：全部设备（白 85% 无底）/ 仅插座/开关（白字 + 半透明白底） */
    void styleFilterButton() {
        if (filterBtn == null) return;
        boolean active = onlySocketSwitch;
        filterBtn.setText(active ? "仅插座/开关" : "全部设备");
        filterBtn.setTextColor(active ? Color.WHITE : 0xD9FFFFFF);
        filterBtn.setTypeface(active ? Typeface.DEFAULT_BOLD : Typeface.DEFAULT);
        GradientDrawable bg = active ? round(0x47FFFFFF, 8) : null;
        filterBtn.setBackground(new RippleDrawable(ColorStateList.valueOf(0x1F000000), bg, null));
    }

    void refreshUiState() {
        runOnUiThread(new Runnable() {
            public void run() {
                boolean logged = !apiKey.isEmpty();
                loginCard.setVisibility(logged ? View.GONE : View.VISIBLE);
                contentBox.setVisibility(logged ? View.VISIBLE : View.GONE);
                tvLogout.setVisibility(logged ? View.VISIBLE : View.GONE);
            }
        });
    }

    void logout() {
        stopRefresh();
        apiKey = "";
        jsessionid = "";
        passId = "";
        sp.edit().remove("apikey").remove("jsessionid").remove("passid").apply();
        devices = new JSONArray();
        deviceBox.removeAllViews();
        inDevicePage = false;
        curId = "";
        curCtrls = new ArrayList<String[]>();
        curInfos = new ArrayList<String[]>();
        loadedParams = false;
        curElectric = new AijiaRules.ElectricReading();
        listHeader.setVisibility(View.VISIBLE);
        refreshUiState();
        toast("已退出登录");
    }

    @Override
    public void onBackPressed() {
        if (overlayHost.getVisibility() == View.VISIBLE) {
            dismissModal();
            return;
        }
        if (inDevicePage) {
            stopRefresh();
            inDevicePage = false;
            renderDevices();
        } else {
            super.onBackPressed();
        }
    }

    @Override
    protected void onPause() {
        super.onPause();
        stopRefresh();
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (inDevicePage && !curId.isEmpty()) startRefresh();
    }

    @Override
    protected void onDestroy() {
        stopRefresh();
        if (handler != null) handler.removeCallbacksAndMessages(null);
        try { ex.shutdownNow(); } catch (Throwable ignored) {}
        super.onDestroy();
    }

    // ---------------- login ----------------

    void doPasswdLogin() {
        if (!clickOk()) return;
        phone = etPhone.getText().toString().trim();
        final String pwd = etPwd.getText().toString().trim();
        if (phone.length() < 5 || pwd.isEmpty()) { toast("请输入手机号和密码"); return; }
        toast("登录中...");
        ex.execute(new Runnable() {
            public void run() {
                try {
                    JSONObject body = new JSONObject();
                    body.put("userAccount", phone);
                    body.put("authType", "10");
                    body.put("authdata", sha1("fetion.com.cn:" + pwd));
                    body.put("virtualAuthdata", md5(pwd));
                    Resp r = Http.postJson(LOGIN + "/base/user/passwdLogin", body.toString(), baseHeaders());
                    String cookie = findCookie(r, "JSESSIONID");
                    JSONObject j = new JSONObject(r.body);
                    if (!"1000000".equals(j.optString("code"))) {
                        toast("登录失败: " + j.optString("message") + " (" + j.optString("code") + ")");
                        return;
                    }
                    jsessionid = cookie;
                    JSONObject d = j.optJSONObject("data");
                    passId = d != null ? d.optString("passId") : "";
                    sp.edit().putString("phone", phone).putString("jsessionid", jsessionid).putString("passid", passId).apply();
                    toast("登录成功");
                    fetchApiKey();
                } catch (Exception e) {
                    toast("登录异常: " + e);
                }
            }
        });
    }

    void doSms() {
        if (!clickOk()) return;
        phone = etPhone.getText().toString().trim();
        if (phone.length() < 5) { toast("请输入手机号"); return; }
        final String code = etCode.getText().toString().trim();
        if (code.isEmpty()) {
            toast("发送验证码中...");
            ex.execute(new Runnable() {
                public void run() {
                    try {
                        JSONObject body = new JSONObject();
                        body.put("phoneNumber", aesHex(phone));
                        Resp r = Http.postJson(LOGIN + "/login/user/uniAuth/sendSmsCode", body.toString(), baseHeaders());
                        JSONObject j = new JSONObject(r.body);
                        toast("验证码请求: " + j.optString("code") + " " + j.optString("message"));
                    } catch (Exception e) {
                        toast("验证码请求异常: " + e);
                    }
                }
            });
            return;
        }
        toast("验证码登录中...");
        ex.execute(new Runnable() {
            public void run() {
                try {
                    JSONObject body = new JSONObject();
                    body.put("phoneNumber", aesHex(phone));
                    body.put("smsCode", code);
                    Resp r = Http.postJson(LOGIN + "/login/user/uniAuth/smsCodeLogin", body.toString(), baseHeaders());
                    String cookie = findCookie(r, "JSESSIONID");
                    JSONObject j = new JSONObject(r.body);
                    if (!"1000000".equals(j.optString("code"))) {
                        toast("登录失败: " + j.optString("message") + " (" + j.optString("code") + ")");
                        return;
                    }
                    jsessionid = cookie;
                    JSONObject d = j.optJSONObject("data");
                    passId = d != null ? d.optString("passId") : "";
                    sp.edit().putString("phone", phone).putString("jsessionid", jsessionid).putString("passid", passId).apply();
                    toast("登录成功");
                    fetchApiKey();
                } catch (Exception e) {
                    toast("登录异常: " + e);
                }
            }
        });
    }

    void fetchApiKey() throws Exception {
        String[] envs = new String[]{"11", "20", "0", "1", "10", "2"};
        String last = "";
        for (String env : envs) {
            String hdr = jsessionid + ":010108:" + env;
            java.util.HashMap<String, String> h = baseHeaders();
            h.put("API_KEY", hdr);
            Resp r = Http.get(BASE + "/espapi/cloud/json/loginByApp?cloudName=CMCC&keyType=0", h);
            JSONObject j = new JSONObject(r.body);
            last = r.body;
            if (j.optInt("resultCode", -1) == 0 && !j.optString("key").isEmpty()) {
                apiKey = j.optString("key");
                sp.edit().putString("apikey", apiKey).apply();
                refreshUiState();
                loadDevicesSync();
                return;
            }
        }
        toast("获取平台凭证失败: " + last);
    }

    // ---------------- devices ----------------

    void refreshDevices() {
        if (apiKey.isEmpty()) { toast("请先登录"); return; }
        toast("加载设备中...");
        ex.execute(new Runnable() {
            public void run() {
                try { loadDevicesSync(); } catch (Exception e) { toast("加载设备异常: " + e); }
            }
        });
    }

    void loadDevicesSync() throws Exception {
        java.util.HashMap<String, String> h = baseHeaders();
        h.put("API_KEY", apiKey);
        String url = BASE + "/espapi/v3/cloud/json/family/devices/list?checkPersistent=true&getAndMuCamera=false&getHyRouter=false&getShared=true&isDescOrder=false&getSource=true&getSecurityDevice=false&getCategoryInfo=false&getSharedFamily=true";
        Resp r = Http.get(url, h);
        JSONObject j = new JSONObject(r.body);
        if (j.optInt("resultCode", -1) != 0) {
            if (j.optInt("resultCode", -1) == 2) { apiKey = ""; sp.edit().remove("apikey").apply(); refreshUiState(); }
            toast("设备列表失败: " + r.body);
            return;
        }
        devices = j.optJSONArray("devices");
        if (devices == null) devices = new JSONArray();
        renderDevices();
    }

    String devId(JSONObject d) {
        String id = d.optString("deviceId");
        if (id == null || id.isEmpty()) id = d.optString("id");
        return id;
    }

    String devName(JSONObject d) {
        JSONArray ps = d.optJSONArray("parameters");
        if (ps != null) {
            for (int i = 0; i < ps.length(); i++) {
                JSONObject p = ps.optJSONObject(i);
                if (p == null) continue;
                String n = p.optString("name");
                if ("deviceName".equalsIgnoreCase(n) || "name".equalsIgnoreCase(n)) {
                    String v = p.optString("value");
                    if (!v.isEmpty()) return v;
                }
            }
        }
        String[] keys = new String[]{"deviceName", "name", "desc", "typeName"};
        for (String k : keys) {
            String t = d.optString(k);
            if (t != null && !t.isEmpty()) return t;
        }
        return devId(d);
    }

    void renderDevices() {
        stopRefresh();
        runOnUiThread(new Runnable() {
            public void run() {
                inDevicePage = false;
                listHeader.setVisibility(View.VISIBLE);
                deviceBox.removeAllViews();
                JSONArray ds = new JSONArray();
                for (int i = 0; i < devices.length(); i++) {
                    JSONObject dd = devices.optJSONObject(i);
                    if (dd == null) continue;
                    if (onlySocketSwitch && !isSocketOrSwitch(dd)) continue;
                    ds.put(dd);
                }
                if (ds.length() == 0) {
                    TextView empty = new TextView(MainActivity.this);
                    empty.setText(devices.length() == 0 ? "暂无设备" : "未找到插座或开关设备，可点右上角切换回「全部设备」");
                    empty.setTextSize(14);
                    empty.setTextColor(0xCCFFFFFF);
                    empty.setLineSpacing(dp(3), 1f);
                    empty.setPadding(dp(4), dp(18), 0, 0);
                    deviceBox.addView(empty);
                    return;
                }
                for (int i = 0; i < ds.length(); i++) {
                    final JSONObject d = ds.optJSONObject(i);
                    if (d == null) continue;
                    String name = devName(d);
                    boolean conn = d.optBoolean("connected", false);

                    LinearLayout card = panel();
                    LinearLayout.LayoutParams llp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                    llp.topMargin = dp(10);
                    card.setLayoutParams(llp);
                    card.setClickable(true);
                    card.setBackground(new RippleDrawable(ColorStateList.valueOf(0x14000000), round(C_CARD, 14), null));
                    card.setOnClickListener(new View.OnClickListener() {
                        public void onClick(View v) {
                            if (!clickOk()) return;
                            openDevice(d);
                        }
                    });

                    LinearLayout row = new LinearLayout(MainActivity.this);
                    row.setOrientation(LinearLayout.HORIZONTAL);
                    row.setGravity(Gravity.CENTER_VERTICAL);
                    row.setPadding(dp(16), dp(16), dp(12), dp(16));

                    LinearLayout iconWrap = new LinearLayout(MainActivity.this);
                    iconWrap.setGravity(Gravity.CENTER);
                    iconWrap.setBackground(round(0xFFEAF2FF, 22));
                    iconWrap.setLayoutParams(new LinearLayout.LayoutParams(dp(44), dp(44)));
                    iconWrap.addView(icon(2, C_PRIMARY, 24));
                    row.addView(iconWrap);

                    LinearLayout col = new LinearLayout(MainActivity.this);
                    col.setOrientation(LinearLayout.VERTICAL);
                    LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
                    clp.leftMargin = dp(12);
                    col.setLayoutParams(clp);
                    TextView tvName = new TextView(MainActivity.this);
                    tvName.setText(name);
                    tvName.setTextSize(17);
                    tvName.setTypeface(Typeface.DEFAULT_BOLD);
                    tvName.setTextColor(C_TEXT);
                    tvName.setMaxLines(2);
                    tvName.setEllipsize(TextUtils.TruncateAt.END);
                    tvName.setLineSpacing(dp(2), 1f);
                    col.addView(tvName);
                    TextView tvState = new TextView(MainActivity.this);
                    tvState.setText(conn ? "设备在线" : "设备离线");
                    tvState.setTextSize(12);
                    tvState.setTextColor(conn ? C_GREEN : C_SUB);
                    tvState.setPadding(0, dp(2), 0, 0);
                    col.addView(tvState);
                    row.addView(col);

                    row.addView(icon(4, 0xFFB4BAC4, 16));
                    card.addView(row);
                    deviceBox.addView(card);
                }
            }
        });
    }

    /** 是否可能是插座 / 开关类设备（按名称、类型名、型号中的关键词判断，与 iOS 版 DeviceItem.isSocketOrSwitch 一致） */
    boolean isSocketOrSwitch(JSONObject d) {
        String tn = "";
        for (String k : new String[]{"typeName", "productName", "categoryName", "mainCategoryName", "deviceTypeName", "productDesc"}) {
            String t = d.optString(k);
            if (t != null && !t.isEmpty()) { tn = t; break; }
        }
        String md = d.optString("model");
        if (md == null || md.isEmpty()) md = d.optString("deviceModel");
        if (md == null || md.isEmpty()) md = d.optString("productModel");
        String text = (devName(d) + " " + tn + " " + (md == null ? "" : md)).toLowerCase(Locale.ROOT);
        String[] keys = new String[]{"插座", "开关", "排插", "插排", "转换器", "通断器", "计量", "电表", "插头", "墙壁",
                "socket", "switch", "plug", "outlet", "relay", "strip", "breaker", "meter"};
        for (String k : keys) {
            if (text.contains(k)) return true;
        }
        return false;
    }

    void openDevice(final JSONObject d) {
        curId = devId(d);
        curName = devName(d);
        curOnline = d.optBoolean("connected", false);
        curCtrls = new ArrayList<String[]>();
        curInfos = new ArrayList<String[]>();
        curElectric = new AijiaRules.ElectricReading();
        loadedParams = false;
        curUsage = usageStore.load(curId);
        inDevicePage = true;
        runOnUiThread(new Runnable() {
            public void run() {
                showDevicePanel(curName, curId);
                renderUsage();
                renderControls();
            }
        });
        startRefresh();
        reloadDevice(curId, curName, false);
    }

    // ---------------- 详情页数据：静默轮询 / 用电统计 / 控制卡 ----------------

    String currentSwitchName() {
        return curCtrls.isEmpty() ? "switch_1" : curCtrls.get(0)[0];
    }

    int ctrlIndex(String pname) {
        for (int i = 0; i < curCtrls.size(); i++) {
            if (curCtrls.get(i)[0].equals(pname)) return i;
        }
        return -1;
    }

    boolean sameCtrls(List<String[]> a, List<String[]> b) {
        if (a.size() != b.size()) return false;
        for (int i = 0; i < a.size(); i++) {
            String[] x = a.get(i), y = b.get(i);
            if (!x[0].equals(y[0]) || !x[1].equals(y[1]) || !x[2].equals(y[2])) return false;
        }
        return true;
    }

    /** 主开关是否处于开启状态（只看插座/开关/电源/灯光类控制项；null 表示未识别到开关参数） */
    Boolean currentSwitchOn() {
        boolean found = false;
        boolean anyOn = false;
        for (int i = 0; i < curCtrls.size(); i++) {
            String[] c = curCtrls.get(i);
            if (AijiaRules.isSwitchLabel(c[2])) {
                found = true;
                if ("1".equals(c[1])) anyOn = true;
            }
        }
        if (!found) return null;
        return Boolean.valueOf(anyOn);
    }

    void startRefresh() {
        stopRefresh();
        refreshRunnable = new Runnable() {
            public void run() {
                if (inDevicePage && !curId.isEmpty()) {
                    reloadDevice(curId, curName, true);
                    handler.postDelayed(this, 3000);
                }
            }
        };
        handler.postDelayed(refreshRunnable, 3000);
    }

    void stopRefresh() {
        if (refreshRunnable != null) {
            handler.removeCallbacks(refreshRunnable);
            refreshRunnable = null;
        }
    }

    void updateOnline(final boolean on) {
        curOnline = on;
        runOnUiThread(new Runnable() {
            public void run() {
                if (onlineLabel != null) onlineLabel.setText(on ? "设备在线" : "设备离线");
            }
        });
    }

    void reloadDevice(final String id, final String name, final boolean silent) {
        ex.execute(new Runnable() {
            public void run() {
                try {
                    java.util.HashMap<String, String> h = baseHeaders();
                    h.put("API_KEY", apiKey);
                    Resp r = Http.get(BASE + "/espapi/v3/cloud/json/family/devices/parameters/get?deviceId=" + id, h);
                    JSONObject j = new JSONObject(r.body);
                    if (j.optInt("resultCode", -1) != 0) {
                        if (!silent) toast("参数读取失败: " + r.body);
                        onReloadFail(id);
                        return;
                    }
                    JSONArray ds = j.optJSONArray("devices");
                    JSONObject dev = (ds != null && ds.length() > 0) ? ds.optJSONObject(0) : null;
                    JSONArray ps = dev != null ? dev.optJSONArray("parameters") : null;
                    final AijiaRules.Parsed parsed = AijiaRules.parseParams(ps);
                    if (!inDevicePage || !id.equals(curId)) return;
                    boolean firstLoad = !loadedParams;
                    boolean ctrlsChanged = !sameCtrls(curCtrls, parsed.ctrls);
                    curCtrls = parsed.ctrls;
                    curInfos = parsed.infos;
                    curElectric = parsed.electric;
                    if (name != null && !name.isEmpty()) curName = name;
                    loadedParams = true;
                    updateOnline(true);
                    // 用电统计：按 deviceId 本地累计；本次用电按「最近一次通电」切分，累计用电持续累加
                    double[] hints = PowerUsageStore.latestHints(curTimerTasks);
                    curUsage = usageStore.record(id, parsed.electric, currentSwitchOn(), hints);
                    renderUsage();
                    if (firstLoad || ctrlsChanged) renderControls();
                    if (!silent) {
                        final String swName = currentSwitchName();
                        runOnUiThread(new Runnable() {
                            public void run() {
                                if (inDevicePage && id.equals(curId)) fetchTimeTasks(id, swName);
                            }
                        });
                    }
                } catch (Exception e) {
                    if (!silent) toast("参数读取异常: " + e);
                    onReloadFail(id);
                }
            }
        });
    }

    void onReloadFail(final String id) {
        if (!inDevicePage || !id.equals(curId)) return;
        updateOnline(false);
        usageStore.markOffline(id);
        curUsage = usageStore.load(id);
        renderUsage();
    }

    void showDevicePanel(final String name, final String id) {
        runOnUiThread(new Runnable() {
            public void run() {
                listHeader.setVisibility(View.GONE);
                deviceBox.removeAllViews();
                curId = id;
                curName = name;
                curTimerTasks = null;

                // top bar: back + centered name + info
                LinearLayout top = new LinearLayout(MainActivity.this);
                top.setOrientation(LinearLayout.HORIZONTAL);
                top.setGravity(Gravity.CENTER_VERTICAL);
                top.setPadding(0, dp(4), 0, dp(4));
                LinearLayout backWrap = new LinearLayout(MainActivity.this);
                backWrap.setGravity(Gravity.CENTER);
                backWrap.setPadding(dp(4), dp(10), dp(16), dp(10));
                backWrap.setClickable(true);
                backWrap.addView(icon(3, Color.WHITE, 18));
                backWrap.setOnClickListener(new View.OnClickListener() {
                    public void onClick(View v) {
                        if (!clickOk()) return;
                        stopRefresh();
                        inDevicePage = false;
                        renderDevices();
                    }
                });
                top.addView(backWrap);
                TextView tvTitle = new TextView(MainActivity.this);
                tvTitle.setText(name);
                tvTitle.setTextSize(19);
                tvTitle.setTypeface(Typeface.DEFAULT_BOLD);
                tvTitle.setTextColor(Color.WHITE);
                tvTitle.setGravity(Gravity.CENTER);
                tvTitle.setSingleLine(true);
                tvTitle.setEllipsize(TextUtils.TruncateAt.END);
                tvTitle.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
                tvTitle.setClickable(true);
                tvTitle.setOnClickListener(new View.OnClickListener() {
                    public void onClick(View v) {
                        if (!clickOk()) return;
                        showInfoDialog();
                    }
                });
                top.addView(tvTitle);
                detailTitle = tvTitle;
                TextView infoBtn = textButton("设备信息", 0xCCFFFFFF, 12);
                infoBtn.setOnClickListener(new View.OnClickListener() {
                    public void onClick(View v) {
                        if (!clickOk()) return;
                        showInfoDialog();
                    }
                });
                top.addView(infoBtn);
                deviceBox.addView(top);

                // hero: plug icon + status
                LinearLayout hero = new LinearLayout(MainActivity.this);
                hero.setOrientation(LinearLayout.VERTICAL);
                hero.setGravity(Gravity.CENTER_HORIZONTAL);
                hero.setPadding(0, dp(10), 0, dp(16));
                LinearLayout plugWrap = new LinearLayout(MainActivity.this);
                plugWrap.setGravity(Gravity.CENTER);
                plugWrap.setLayoutParams(new LinearLayout.LayoutParams(dp(56), dp(56)));
                plugWrap.addView(icon(2, Color.WHITE, 40));
                hero.addView(plugWrap);
                onlineLabel = new TextView(MainActivity.this);
                onlineLabel.setText(curOnline ? "设备在线" : "设备离线");
                onlineLabel.setTextSize(13);
                onlineLabel.setTextColor(0xE6FFFFFF);
                onlineLabel.setPadding(0, dp(6), 0, 0);
                hero.addView(onlineLabel);
                deviceBox.addView(hero);

                // 控制卡片容器（由 renderControls 填充）
                controlsBox = new LinearLayout(MainActivity.this);
                controlsBox.setOrientation(LinearLayout.VERTICAL);
                deviceBox.addView(controlsBox);

                // 用电统计卡片（电压 / 电流 / 功率 / 本次与累计用电）
                buildUsageCard();

                // timer section
                TextView section = new TextView(MainActivity.this);
                section.setText("定时与倒计时");
                section.setTextSize(15);
                section.setTypeface(Typeface.DEFAULT_BOLD);
                section.setTextColor(Color.WHITE);
                section.setPadding(dp(2), dp(20), 0, dp(8));
                deviceBox.addView(section);

                LinearLayout timerBtns = new LinearLayout(MainActivity.this);
                timerBtns.setOrientation(LinearLayout.HORIZONTAL);
                TextView bAdd = outlineButton("添加定时");
                bAdd.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
                bAdd.setOnClickListener(new View.OnClickListener() {
                    public void onClick(View v) {
                        if (!clickOk()) return;
                        showAddTimerDialog(curId, currentSwitchName());
                    }
                });
                timerBtns.addView(bAdd);
                TextView bCd = outlineButton("倒计时");
                LinearLayout.LayoutParams cdlp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
                cdlp.leftMargin = dp(10);
                bCd.setLayoutParams(cdlp);
                bCd.setOnClickListener(new View.OnClickListener() {
                    public void onClick(View v) {
                        if (!clickOk()) return;
                        showCountdownDialog(curId, currentSwitchName());
                    }
                });
                timerBtns.addView(bCd);
                deviceBox.addView(timerBtns);

                timerBox = new LinearLayout(MainActivity.this);
                timerBox.setOrientation(LinearLayout.VERTICAL);
                deviceBox.addView(timerBox);
            }
        });
    }

    // ---------------- 控制卡片 ----------------

    void renderControls() {
        runOnUiThread(new Runnable() {
            public void run() {
                if (controlsBox == null) return;
                controlsBox.removeAllViews();
                if (!loadedParams) return;
                if (curCtrls.isEmpty()) {
                    TextView none = new TextView(MainActivity.this);
                    none.setText("暂无可控制的开关参数");
                    none.setTextSize(13);
                    none.setTextColor(0xCCFFFFFF);
                    none.setPadding(dp(2), dp(14), 0, 0);
                    controlsBox.addView(none);
                    return;
                }
                for (int ci = 0; ci < curCtrls.size(); ci++) {
                    final String pname = curCtrls.get(ci)[0];
                    final String plabel = curCtrls.get(ci)[2];
                    final boolean on = "1".equals(curCtrls.get(ci)[1]);
                    final boolean isLock = plabel.equals("童锁");
                    final boolean isMemory = plabel.equals("断电记忆");
                    final boolean orange = isLock || isMemory;

                    LinearLayout card = panel();
                    LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                    clp.topMargin = dp(10);
                    card.setLayoutParams(clp);

                    LinearLayout row = new LinearLayout(MainActivity.this);
                    row.setOrientation(LinearLayout.HORIZONTAL);
                    row.setGravity(Gravity.CENTER_VERTICAL);
                    row.setPadding(dp(16), dp(16), dp(14), dp(16));

                    LinearLayout iconWrap = new LinearLayout(MainActivity.this);
                    iconWrap.setGravity(Gravity.CENTER);
                    iconWrap.setBackground(round(orange ? 0xFFFFF0E6 : 0xFFEAF2FF, 22));
                    iconWrap.setLayoutParams(new LinearLayout.LayoutParams(dp(44), dp(44)));
                    iconWrap.addView(icon(isLock ? 1 : 0, orange ? C_ORANGE : C_PRIMARY, 24));
                    row.addView(iconWrap);

                    LinearLayout col = new LinearLayout(MainActivity.this);
                    col.setOrientation(LinearLayout.VERTICAL);
                    LinearLayout.LayoutParams colp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
                    colp.leftMargin = dp(12);
                    col.setLayoutParams(colp);
                    TextView t = new TextView(MainActivity.this);
                    t.setText(plabel);
                    t.setTextSize(17);
                    t.setTextColor(C_TEXT);
                    t.setMaxLines(2);
                    t.setEllipsize(TextUtils.TruncateAt.END);
                    col.addView(t);
                    final TextView st = new TextView(MainActivity.this);
                    st.setTextSize(12);
                    st.setPadding(0, dp(2), 0, 0);
                    col.addView(st);
                    row.addView(col);

                    final TextView btn = outlineButton("");
                    btn.setPadding(dp(14), dp(9), dp(14), dp(9));
                    btn.setSingleLine(true);
                    btn.setGravity(Gravity.CENTER);
                    btn.setMinWidth(dp(62));
                    applyCtrlUi(st, btn, isLock, on);
                    btn.setOnClickListener(new View.OnClickListener() {
                        public void onClick(View v) {
                            if (!clickOk()) return;
                            int idx = ctrlIndex(pname);
                            if (idx < 0) return;
                            boolean curOn = "1".equals(curCtrls.get(idx)[1]);
                            boolean newOn = !curOn;
                            curCtrls.get(idx)[1] = newOn ? "1" : "0";
                            applyCtrlUi(st, btn, isLock, newOn);
                            sendControl(curId, pname, newOn ? "1" : "0", curName, st, btn, isLock, curOn, idx);
                        }
                    });
                    row.addView(btn);
                    card.addView(row);
                    controlsBox.addView(card);
                }
            }
        });
    }

    // ---------------- 用电统计卡片（逐项对齐 iOS 版 UsageCardView） ----------------

    void buildUsageCard() {
        LinearLayout card = panel();
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(14);
        card.setLayoutParams(lp);
        card.setPadding(dp(16), dp(14), dp(16), dp(14));

        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);
        TextView title = new TextView(this);
        title.setText("用电统计");
        title.setTextSize(15);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(C_TEXT);
        title.setSingleLine(true);
        title.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        header.addView(title);
        usageSource = new TextView(this);
        usageSource.setText("读取中...");
        usageSource.setTextSize(11);
        usageSource.setTextColor(C_PRIMARY);
        usageSource.setSingleLine(true);
        header.addView(usageSource);
        card.addView(header);

        usageMetricsBox = new LinearLayout(this);
        usageMetricsBox.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams mlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        mlp.topMargin = dp(10);
        usageMetricsBox.setLayoutParams(mlp);
        usageV = makeUsageMetric(usageMetricsBox, "电压 (V)", C_PRIMARY);
        usageC = makeUsageMetric(usageMetricsBox, "电流 (A)", C_ORANGE);
        usageP = makeUsageMetric(usageMetricsBox, "功率 (W)", C_GREEN);
        card.addView(usageMetricsBox);

        usageSep = new View(this);
        usageSep.setBackgroundColor(C_LINE);
        LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1));
        slp.topMargin = dp(10);
        slp.bottomMargin = dp(6);
        usageSep.setLayoutParams(slp);
        card.addView(usageSep);

        usageEnergyBox = new LinearLayout(this);
        usageEnergyBox.setOrientation(LinearLayout.VERTICAL);
        usageCycle = addUsageEnergyRow(usageEnergyBox, "本次用电");
        usageTotal = addUsageEnergyRow(usageEnergyBox, "累计用电");
        card.addView(usageEnergyBox);

        usageEmpty = new TextView(this);
        usageEmpty.setText("暂未读取到电压、电流等电气数据（该设备可能未提供计量功能）");
        usageEmpty.setTextSize(12);
        usageEmpty.setTextColor(C_SUB);
        usageEmpty.setLineSpacing(dp(2), 1f);
        usageEmpty.setPadding(0, dp(10), 0, 0);
        usageEmpty.setVisibility(View.GONE);
        card.addView(usageEmpty);

        usageNote = new TextView(this);
        usageNote.setText("本次用电：每次重新通电后从头统计；累计用电持续累加、不清零。");
        usageNote.setTextSize(11);
        usageNote.setTextColor(C_SUB);
        usageNote.setLineSpacing(dp(2), 1f);
        usageNote.setPadding(0, dp(10), 0, 0);
        usageNote.setVisibility(View.GONE);
        card.addView(usageNote);

        deviceBox.addView(card);
    }

    TextView makeUsageMetric(LinearLayout parent, String label, int color) {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        if (parent.getChildCount() > 0) lp.leftMargin = dp(8);
        col.setLayoutParams(lp);

        TextView val = new TextView(this);
        val.setText("--");
        val.setTextSize(20);
        val.setTypeface(Typeface.DEFAULT_BOLD);
        val.setTextColor(color);
        val.setGravity(Gravity.CENTER);
        val.setSingleLine(true);
        val.setAutoSizeTextTypeUniformWithConfiguration(9, 20, 1, TypedValue.COMPLEX_UNIT_SP);
        col.addView(val, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        TextView t = new TextView(this);
        t.setText(label);
        t.setTextSize(11);
        t.setTextColor(C_SUB);
        t.setGravity(Gravity.CENTER);
        t.setSingleLine(true);
        LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        tlp.topMargin = dp(2);
        col.addView(t, tlp);

        parent.addView(col);
        return val;
    }

    TextView addUsageEnergyRow(LinearLayout parent, String title) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(5), 0, dp(5));
        TextView t = new TextView(this);
        t.setText(title);
        t.setTextSize(13);
        t.setTextColor(C_SUB);
        t.setSingleLine(true);
        t.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        row.addView(t);

        TextView val = new TextView(this);
        val.setText("0.0000 kWh");
        val.setTextSize(17);
        val.setTypeface(Typeface.DEFAULT_BOLD);
        val.setTextColor(C_TEXT);
        val.setGravity(Gravity.END);
        val.setSingleLine(true);
        val.setAutoSizeTextTypeUniformWithConfiguration(10, 17, 1, TypedValue.COMPLEX_UNIT_SP);
        row.addView(val);

        parent.addView(row);
        return val;
    }

    String fmtKwh(double v) {
        double a = Math.max(0, v);
        if (a >= 100) return String.format(Locale.US, "%.2f", a);
        if (a >= 10) return String.format(Locale.US, "%.3f", a);
        return String.format(Locale.US, "%.4f", a);
    }

    void renderUsage() {
        runOnUiThread(new Runnable() {
            public void run() {
                if (usageSource == null) return;
                boolean hasInstant = loadedParams && curElectric != null && curElectric.hasInstant();
                boolean hasEnergy = loadedParams && curElectric != null && curElectric.energyKwh != null;
                boolean hasUsage = curUsage != null && curUsage.hasData();
                boolean any = hasInstant || hasEnergy || hasUsage;
                boolean online = curOnline;

                if (!loadedParams) {
                    usageSource.setText("读取中...");
                    usageSource.setTextColor(C_PRIMARY);
                } else if (!online && !any) {
                    usageSource.setText("设备离线");
                    usageSource.setTextColor(C_SUB);
                } else if (curElectric == null) {
                    usageSource.setText("未获取到数据");
                    usageSource.setTextColor(C_SUB);
                } else if (hasEnergy && curUsage.mode == 1) {
                    usageSource.setText(online ? "设备计量" : "设备离线 · 缓存");
                    usageSource.setTextColor(online ? C_PRIMARY : C_SUB);
                } else if (curUsage.mode == 2) {
                    usageSource.setText(online ? "功率估算" : "设备离线 · 缓存");
                    usageSource.setTextColor(online ? C_ORANGE : C_SUB);
                } else if (hasInstant) {
                    usageSource.setText(online ? "实时读数" : "设备离线 · 缓存");
                    usageSource.setTextColor(online ? C_PRIMARY : C_SUB);
                } else {
                    usageSource.setText("无电气参数");
                    usageSource.setTextColor(C_SUB);
                }

                usageMetricsBox.setVisibility(hasInstant ? View.VISIBLE : View.GONE);
                usageEnergyBox.setVisibility((hasEnergy || hasUsage) ? View.VISIBLE : View.GONE);
                usageSep.setVisibility((hasInstant && (hasEnergy || hasUsage)) ? View.VISIBLE : View.GONE);
                usageEmpty.setVisibility((any || !loadedParams) ? View.GONE : View.VISIBLE);
                usageNote.setVisibility(any ? View.VISIBLE : View.GONE);

                if (loadedParams && !any && online) {
                    usageEmpty.setText("暂未读取到电压、电流等电气数据（该设备可能未提供计量功能）");
                } else if (loadedParams && !any && !online) {
                    usageEmpty.setText("设备离线，且本机尚未保存该设备的用电数据");
                }

                if (hasInstant && curElectric.voltage != null) {
                    usageV.setText(String.format(Locale.US, "%.1f", curElectric.voltage.doubleValue()));
                } else {
                    usageV.setText("--");
                }
                if (hasInstant && curElectric.current != null) {
                    double c = curElectric.current.doubleValue();
                    usageC.setText(c >= 100 ? String.format(Locale.US, "%.1f", c) : String.format(Locale.US, "%.3f", c));
                } else {
                    usageC.setText("--");
                }
                Double p = hasInstant ? curElectric.effectivePowerW() : null;
                if (p != null) {
                    double pv = p.doubleValue();
                    usageP.setText(pv >= 1000 ? String.format(Locale.US, "%.0f", pv) : String.format(Locale.US, "%.1f", pv));
                } else {
                    usageP.setText("--");
                }

                double fallback = (curElectric != null && curElectric.energyKwh != null) ? curElectric.energyKwh.doubleValue() : 0;
                usageCycle.setText(fmtKwh(hasUsage ? curUsage.cycleKwh : fallback) + " kWh");
                usageTotal.setText(fmtKwh(hasUsage ? curUsage.totalKwh() : fallback) + " kWh");

                if (!online && any) {
                    usageNote.setText("设备离线：显示本机保存的最后一次用电统计，重新联网后自动继续累计。");
                } else if (curUsage != null && curUsage.mode == 2) {
                    usageNote.setText("功率估算：设备未上报累计电量，按实时功率估算（仅在打开本页时累计）；插座关闭后本次用电并入累计并归零，下次通电重新统计。");
                } else if (curUsage != null && curUsage.mode == 1 && curUsage.hasSession && curUsage.sessionStartAt > 0) {
                    String ts = new SimpleDateFormat("MM-dd HH:mm", Locale.CHINA).format(new Date((long) (curUsage.sessionStartAt * 1000)));
                    if (curUsage.lastSwitchOn == 0) {
                        usageNote.setText("本次用电：最近一次通电（" + ts + " 起）的用电，当前插座已关闭，再次通电后重新统计；累计用电持续累加、不清零。");
                    } else {
                        usageNote.setText("本次用电：自 " + ts + " 起单独统计（每次重新通电后自动重新起算）；累计用电持续累加、不清零。");
                    }
                } else {
                    usageNote.setText("本次用电：每次重新通电后从头统计；累计用电持续累加、不清零。");
                }
            }
        });
    }

    void applyCtrlUi(TextView st, TextView btn, boolean isLock, boolean on) {
        if (isLock) {
            st.setText(on ? "已锁定，插座按键失效" : "未锁定");
        } else {
            st.setText(on ? "已开启" : "已关闭");
        }
        st.setTextColor(on ? (isLock ? C_ORANGE : C_GREEN) : C_SUB);
        String btnText = isLock ? (on ? "解锁" : "锁定") : (on ? "关闭" : "打开");
        btn.setText(btnText);
        if (on) {
            rippleOutline(btn, C_CARD, 8, C_LINE);
            btn.setTextColor(C_TEXT);
            btn.setTypeface(Typeface.DEFAULT);
        } else {
            rippleBg(btn, C_PRIMARY, 8);
            btn.setTextColor(Color.WHITE);
            btn.setTypeface(Typeface.DEFAULT_BOLD);
        }
    }

    // ---------------- info / rename ----------------

    void showInfoDialog() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        for (int i = 0; i < curInfos.size(); i++) {
            String k = curInfos.get(i)[0];
            String v = curInfos.get(i)[1];
            LinearLayout row = new LinearLayout(this);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setPadding(0, dp(6), 0, dp(6));
            TextView tk = new TextView(this);
            tk.setText(k);
            tk.setTextSize(14);
            tk.setTextColor(C_SUB);
            tk.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
            row.addView(tk);
            TextView tvv = new TextView(this);
            tvv.setText(v);
            tvv.setTextSize(14);
            tvv.setTextColor(C_TEXT);
            row.addView(tvv);
            box.addView(row);
        }
        LinearLayout idRow = new LinearLayout(this);
        idRow.setOrientation(LinearLayout.HORIZONTAL);
        idRow.setPadding(0, dp(6), 0, dp(6));
        TextView ik = new TextView(this);
        ik.setText("设备ID");
        ik.setTextSize(14);
        ik.setTextColor(C_SUB);
        ik.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        idRow.addView(ik);
        TextView iv = new TextView(this);
        iv.setText(curId);
        iv.setTextSize(13);
        iv.setTextColor(C_TEXT);
        idRow.addView(iv);
        box.addView(idRow);

        View div = new View(this);
        div.setBackgroundColor(C_LINE);
        LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1));
        dlp.topMargin = dp(8);
        dlp.bottomMargin = dp(4);
        div.setLayoutParams(dlp);
        box.addView(div);

        box.addView(smallLabel("设备名称"));
        final EditText etName = new EditText(this);
        etName.setText(curName);
        etName.setTextSize(15);
        etName.setTextColor(C_TEXT);
        etName.setBackground(roundStroke(0xFFF5F7FB, 8, C_LINE, 1));
        etName.setPadding(dp(12), dp(10), dp(12), dp(10));
        etName.setLayoutParams(new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        box.addView(etName);

        showModal("设备信息", box, "关闭", "保存名称", new Runnable() {
            public void run() { doRename(etName.getText().toString()); }
        });
    }

    void doRename(final String newName) {
        if (newName == null || newName.trim().isEmpty()) { toast("名称不能为空"); return; }
        final String nm = newName.trim();
        if (nm.equals(curName)) return;
        toast("重命名中...");
        ex.execute(new Runnable() {
            public void run() {
                try {
                    JSONObject dev = new JSONObject();
                    dev.put("desc", nm);
                    dev.put("newDevice", false);
                    JSONObject body = new JSONObject();
                    body.put("device", dev);
                    java.util.HashMap<String, String> h = baseHeaders();
                    h.put("API_KEY", apiKey);
                    h.put("Content-Type", "application/json;charset=UTF-8");
                    Resp r = Http.put(BASE + "/espapi/cloud/json/devices/" + curId, body.toString(), h);
                    JSONObject j = new JSONObject(r.body);
                    if (j.optInt("resultCode", -1) == 0) {
                        toast("已重命名");
                        for (int i = 0; i < devices.length(); i++) {
                            JSONObject d = devices.optJSONObject(i);
                            if (d != null && curId.equals(devId(d))) d.put("desc", nm);
                        }
                        curName = nm;
                        runOnUiThread(new Runnable() {
                            public void run() {
                                if (detailTitle != null) detailTitle.setText(nm);
                            }
                        });
                        reloadDevice(curId, nm, true);
                    } else {
                        toast("重命名失败: " + r.body);
                    }
                } catch (Exception e) {
                    toast("重命名异常: " + e);
                }
            }
        });
    }

    // ---------------- timers ----------------

    void fetchTimeTasks(final String id, final String switchName) {
        ex.execute(new Runnable() {
            public void run() {
                try {
                    java.util.HashMap<String, String> h = baseHeaders();
                    h.put("API_KEY", apiKey);
                    Resp r = Http.get(BASE + "/espapi/cloud/json/timeTask?deviceId=" + id, h);
                    JSONObject j = new JSONObject(r.body);
                    if (j.optInt("resultCode", -1) != 0) {
                        toast("定时读取失败: " + r.body);
                        return;
                    }
                    final JSONArray tasks = j.optJSONArray("timeTasks");
                    runOnUiThread(new Runnable() {
                        public void run() {
                            if (inDevicePage && id.equals(curId)) renderTimers(id, switchName, tasks);
                        }
                    });
                } catch (Exception e) {
                    toast("定时读取异常: " + e);
                }
            }
        });
    }

    static String[] dowNames = new String[]{"", "日", "一", "二", "三", "四", "五", "六"};

    String[] parseSchedule(JSONObject t) {
        String sch = t.optString("schedule");
        int type = t.optInt("scheduleType", 1);
        String[] f = sch.split(" ");
        String hm = "";
        String desc = sch;
        if (f.length >= 6) {
            try {
                hm = String.format("%02d:%02d", Integer.parseInt(f[2]), Integer.parseInt(f[1]));
            } catch (Exception e) { hm = ""; }
            if (type == 2) {
                desc = "倒计时 · " + f[4] + "月" + f[3] + "日 " + hm + " 执行";
            } else if (f.length == 7 && !"*".equals(f[6]) && !"?".equals(f[6])) {
                desc = "仅一次 · " + f[6] + "-" + f[4] + "-" + f[3];
            } else {
                String dow = f[5];
                if ("1,2,3,4,5,6,7".equals(dow) || "*".equals(dow) || "?".equals(dow)) {
                    desc = "每天";
                } else {
                    StringBuilder sb = new StringBuilder("每周 ");
                    for (String d : dow.split(",")) {
                        try {
                            int k = Integer.parseInt(d.trim());
                            if (k >= 1 && k <= 7) sb.append(dowNames[k]).append(" ");
                        } catch (Exception ignored) {}
                    }
                    desc = sb.toString().trim();
                }
            }
        }
        return new String[]{hm, desc};
    }

    void renderTimers(final String id, final String switchName, final JSONArray tasks) {
        if (timerBox == null) return;
        curTimerTasks = tasks;
        timerBox.removeAllViews();
        if (tasks == null || tasks.length() == 0) {
            TextView tv = new TextView(this);
            tv.setText("暂无定时");
            tv.setTextSize(13);
            tv.setTextColor(0xCCFFFFFF);
            tv.setPadding(dp(4), dp(12), 0, 0);
            timerBox.addView(tv);
            return;
        }
        for (int i = 0; i < tasks.length(); i++) {
            final JSONObject t = tasks.optJSONObject(i);
            if (t == null) continue;
            final int taskId = t.optInt("id");
            String pv = "";
            JSONArray ps = t.optJSONArray("parameters");
            if (ps != null && ps.length() > 0) {
                JSONObject p0 = ps.optJSONObject(0);
                if (p0 != null) pv = p0.optString("value");
            }
            boolean actOn = "1".equals(pv);
            String[] sch = parseSchedule(t);
            final boolean enabled = t.optInt("status", 1) == 1;

            LinearLayout card = panel();
            LinearLayout.LayoutParams llp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            llp.topMargin = dp(10);
            card.setLayoutParams(llp);

            LinearLayout row = new LinearLayout(this);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dp(16), dp(14), dp(10), dp(14));

            LinearLayout col = new LinearLayout(this);
            col.setOrientation(LinearLayout.VERTICAL);
            col.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
            TextView tvTime = new TextView(this);
            tvTime.setText(sch[0].isEmpty() ? sch[1] : sch[0]);
            tvTime.setTextSize(19);
            tvTime.setTypeface(Typeface.DEFAULT_BOLD);
            tvTime.setTextColor(enabled ? C_TEXT : 0xFFAEB4BE);
            col.addView(tvTime);
            TextView tvDesc = new TextView(this);
            tvDesc.setText(sch[1] + " · " + (actOn ? "打开设备" : "关闭设备"));
            tvDesc.setTextSize(12);
            tvDesc.setTextColor(C_SUB);
            tvDesc.setPadding(0, dp(2), 0, 0);
            col.addView(tvDesc);
            row.addView(col);

            TextView toggle = textButton(enabled ? "已启用" : "已停用", enabled ? C_PRIMARY : C_SUB, 13);
            toggle.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    if (!clickOk()) return;
                    setTaskStatus(id, switchName, t, enabled ? 2 : 1);
                }
            });
            row.addView(toggle);

            LinearLayout delWrap = new LinearLayout(this);
            delWrap.setGravity(Gravity.CENTER);
            delWrap.setPadding(dp(10), dp(8), dp(10), dp(8));
            delWrap.setClickable(true);
            delWrap.addView(icon(8, C_RED, 14));
            delWrap.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    if (!clickOk()) return;
                    confirmDelete(id, switchName, taskId);
                }
            });
            row.addView(delWrap);

            card.addView(row);
            timerBox.addView(card);
        }
    }

    void setTaskStatus(final String devId, final String switchName, JSONObject task, final int st) {
        toast("更新定时...");
        try {
            final JSONObject body = new JSONObject(task.toString());
            body.put("status", st);
            final int taskId = task.optInt("id");
            ex.execute(new Runnable() {
                public void run() {
                    try {
                        java.util.HashMap<String, String> h = baseHeaders();
                        h.put("API_KEY", apiKey);
                        Resp r = Http.put(BASE + "/espapi/cloud/json/timeTask/" + taskId, body.toString(), h);
                        JSONObject j = new JSONObject(r.body);
                        if (j.optInt("resultCode", -1) == 0) toast("定时已" + (st == 1 ? "启用" : "停用"));
                        else toast("操作失败: " + r.body);
                        fetchTimeTasks(devId, switchName);
                    } catch (Exception e) { toast("操作异常: " + e); }
                }
            });
        } catch (Exception e) { toast("操作异常: " + e); }
    }

    void confirmDelete(final String devId, final String switchName, final int taskId) {
        TextView msg = new TextView(this);
        msg.setText("确定删除这条定时任务吗？");
        msg.setTextSize(14);
        msg.setTextColor(C_TEXT);
        msg.setPadding(0, dp(4), 0, dp(4));
        showModal("删除定时", msg, "取消", "删除", new Runnable() {
            public void run() {
                ex.execute(new Runnable() {
                    public void run() {
                        try {
                            java.util.HashMap<String, String> h = baseHeaders();
                            h.put("API_KEY", apiKey);
                            Resp r = Http.delete(BASE + "/espapi/cloud/json/timeTask/" + taskId, h);
                            JSONObject j = new JSONObject(r.body);
                            if (j.optInt("resultCode", -1) == 0) toast("已删除");
                            else toast("删除失败: " + r.body);
                            fetchTimeTasks(devId, switchName);
                        } catch (Exception e) { toast("删除异常: " + e); }
                    }
                });
            }
        });
    }

    EditText numField(String hint, String value) {
        EditText e = new EditText(this);
        e.setHint(hint);
        e.setInputType(InputType.TYPE_CLASS_NUMBER);
        e.setFilters(new InputFilter[]{new InputFilter.LengthFilter(2)});
        e.setText(value);
        e.setTextSize(20);
        e.setGravity(Gravity.CENTER);
        e.setTextColor(C_TEXT);
        e.setHintTextColor(0xFFA9AFB8);
        e.setBackground(roundStroke(0xFFF5F7FB, 8, C_LINE, 1));
        e.setPadding(dp(8), dp(10), dp(8), dp(10));
        return e;
    }

    void showAddTimerDialog(final String devId, final String switchName) {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);

        box.addView(smallLabel("执行动作"));
        LinearLayout actRow = new LinearLayout(this);
        actRow.setOrientation(LinearLayout.HORIZONTAL);
        final TextView btnOn = segButton("打开", true);
        btnOn.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        final TextView btnOff = segButton("关闭", false);
        LinearLayout.LayoutParams offlp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        offlp.leftMargin = dp(8);
        btnOff.setLayoutParams(offlp);
        actRow.addView(btnOn);
        actRow.addView(btnOff);
        box.addView(actRow);
        final boolean[] actOn = new boolean[]{true};
        btnOn.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                actOn[0] = true;
                styleSeg(btnOn, true); styleSeg(btnOff, false);
            }
        });
        btnOff.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                actOn[0] = false;
                styleSeg(btnOn, false); styleSeg(btnOff, true);
            }
        });

        box.addView(smallLabel("时间"));
        LinearLayout timeRow = new LinearLayout(this);
        timeRow.setOrientation(LinearLayout.HORIZONTAL);
        timeRow.setGravity(Gravity.CENTER_VERTICAL);
        Calendar now = Calendar.getInstance();
        final EditText etHour = numField("时", String.format("%02d", now.get(Calendar.HOUR_OF_DAY)));
        etHour.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        timeRow.addView(etHour);
        TextView colon = new TextView(this);
        colon.setText(":");
        colon.setTextSize(20);
        colon.setTextColor(C_TEXT);
        colon.setPadding(dp(10), 0, dp(10), 0);
        timeRow.addView(colon);
        final EditText etMinute = numField("分", String.format("%02d", now.get(Calendar.MINUTE)));
        etMinute.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        timeRow.addView(etMinute);
        box.addView(timeRow);

        box.addView(smallLabel("重复（不选则仅执行一次）"));
        final TextView[] dayBtns = new TextView[7];
        final boolean[] daySel = new boolean[7];
        LinearLayout dayRow = new LinearLayout(this);
        dayRow.setOrientation(LinearLayout.HORIZONTAL);
        for (int i = 0; i < 7; i++) {
            final int idx = i;
            dayBtns[i] = segButton(dowNames[i + 1], false);
            dayBtns[i].setPadding(0, dp(8), 0, dp(8));
            LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
            if (i > 0) dlp.leftMargin = dp(4);
            dayBtns[i].setLayoutParams(dlp);
            dayBtns[i].setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    daySel[idx] = !daySel[idx];
                    styleSeg(dayBtns[idx], daySel[idx]);
                }
            });
            dayRow.addView(dayBtns[i]);
        }
        box.addView(dayRow);

        showModal("添加定时", box, "取消", "保存", new Runnable() {
            public void run() {
                int hh, mm;
                try {
                    hh = Integer.parseInt(etHour.getText().toString().trim());
                    mm = Integer.parseInt(etMinute.getText().toString().trim());
                } catch (Exception e) {
                    toast("时间格式不正确");
                    return;
                }
                if (hh < 0 || hh > 23 || mm < 0 || mm > 59) { toast("时间超出范围"); return; }
                StringBuilder dow = new StringBuilder();
                for (int i = 0; i < 7; i++) {
                    if (daySel[i]) {
                        if (dow.length() > 0) dow.append(",");
                        dow.append(i + 1);
                    }
                }
                String schedule;
                if (dow.length() == 0) {
                    Calendar c = Calendar.getInstance();
                    c.set(Calendar.HOUR_OF_DAY, hh);
                    c.set(Calendar.MINUTE, mm);
                    c.set(Calendar.SECOND, 0);
                    if (c.getTimeInMillis() <= System.currentTimeMillis()) c.add(Calendar.DAY_OF_MONTH, 1);
                    schedule = String.format("0 %d %d %d %d ? %d", mm, hh, c.get(Calendar.DAY_OF_MONTH), c.get(Calendar.MONTH) + 1, c.get(Calendar.YEAR));
                } else {
                    schedule = String.format("0 %d %d ? * %s", mm, hh, dow.toString());
                }
                createTask(devId, switchName, 1, schedule, actOn[0] ? "1" : "0");
            }
        });
    }

    void showCountdownDialog(final String devId, final String switchName) {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);

        box.addView(smallLabel("分钟"));
        final EditText etMin = new EditText(this);
        etMin.setHint("分钟数");
        etMin.setInputType(InputType.TYPE_CLASS_NUMBER);
        etMin.setText("5");
        etMin.setTextSize(15);
        etMin.setTextColor(C_TEXT);
        etMin.setHintTextColor(0xFFA9AFB8);
        etMin.setBackground(roundStroke(0xFFF5F7FB, 8, C_LINE, 1));
        etMin.setPadding(dp(12), dp(11), dp(12), dp(11));
        box.addView(etMin);

        LinearLayout quick = new LinearLayout(this);
        quick.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams qlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        qlp.topMargin = dp(10);
        quick.setLayoutParams(qlp);
        final int[] presets = new int[]{5, 15, 30, 60};
        for (int i = 0; i < presets.length; i++) {
            final int v = presets[i];
            TextView q = outlineButton(v + " 分钟");
            q.setTextSize(13);
            q.setPadding(dp(4), dp(8), dp(4), dp(8));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
            if (i > 0) lp.leftMargin = dp(6);
            q.setLayoutParams(lp);
            q.setOnClickListener(new View.OnClickListener() {
                public void onClick(View view) { etMin.setText(String.valueOf(v)); }
            });
            quick.addView(q);
        }
        box.addView(quick);

        box.addView(smallLabel("倒计时结束后"));
        LinearLayout actRow = new LinearLayout(this);
        actRow.setOrientation(LinearLayout.HORIZONTAL);
        final TextView btnOn = segButton("打开设备", false);
        btnOn.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        final TextView btnOff = segButton("关闭设备", true);
        LinearLayout.LayoutParams offlp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        offlp.leftMargin = dp(8);
        btnOff.setLayoutParams(offlp);
        actRow.addView(btnOn);
        actRow.addView(btnOff);
        box.addView(actRow);
        final boolean[] actOn = new boolean[]{false};
        btnOn.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                actOn[0] = true;
                styleSeg(btnOn, true); styleSeg(btnOff, false);
            }
        });
        btnOff.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                actOn[0] = false;
                styleSeg(btnOn, false); styleSeg(btnOff, true);
            }
        });

        showModal("倒计时", box, "取消", "开始", new Runnable() {
            public void run() {
                int min = 5;
                try { min = Integer.parseInt(etMin.getText().toString().trim()); } catch (Exception e) {}
                if (min <= 0) min = 1;
                Calendar c = Calendar.getInstance();
                c.add(Calendar.MINUTE, min);
                String schedule = String.format("%d %d %d %d %d ? %d",
                        c.get(Calendar.SECOND), c.get(Calendar.MINUTE), c.get(Calendar.HOUR_OF_DAY),
                        c.get(Calendar.DAY_OF_MONTH), c.get(Calendar.MONTH) + 1, c.get(Calendar.YEAR));
                createTask(devId, switchName, 2, schedule, actOn[0] ? "1" : "0");
            }
        });
    }

    void createTask(final String devId, final String switchName, final int scheduleType, final String schedule, final String value) {
        toast("创建任务...");
        ex.execute(new Runnable() {
            public void run() {
                try {
                    JSONObject p = new JSONObject();
                    p.put("name", switchName);
                    p.put("value", value);
                    JSONArray ps = new JSONArray();
                    ps.put(p);
                    JSONObject body = new JSONObject();
                    body.put("deviceId", devId);
                    body.put("name", "on");
                    body.put("scheduleType", scheduleType);
                    body.put("status", 1);
                    body.put("schedule", schedule);
                    body.put("taskType", 1);
                    body.put("parameters", ps);
                    java.util.HashMap<String, String> h = baseHeaders();
                    h.put("API_KEY", apiKey);
                    Resp r = Http.postJson(BASE + "/espapi/cloud/json/timeTask", body.toString(), h);
                    JSONObject j = new JSONObject(r.body);
                    if (j.optInt("resultCode", -1) == 0) toast("任务已创建");
                    else toast("创建失败: " + r.body);
                    fetchTimeTasks(devId, switchName);
                } catch (Exception e) {
                    toast("创建异常: " + e);
                }
            }
        });
    }

    // ---------------- control ----------------

    void sendControl(final String id, final String pname, final String content, final String devName, final TextView st, final TextView btn, final boolean isLock, final boolean prevOn, final int ctrlIdx) {
        toast("发送控制指令...");
        ex.execute(new Runnable() {
            public void run() {
                try {
                    JSONObject p = new JSONObject();
                    p.put("name", pname);
                    p.put("content", content);
                    JSONArray arr = new JSONArray();
                    arr.put(p);
                    JSONObject params = new JSONObject();
                    params.put("param", arr);
                    JSONObject body = new JSONObject();
                    body.put("parameters", params);
                    body.put("deviceId", id);
                    java.util.HashMap<String, String> h = baseHeaders();
                    h.put("API_KEY", apiKey);
                    h.put("Content-Type", "application/json;charset=UTF-8");
                    Resp r = Http.put(BASE + "/espapi/cloud/json/devices/" + id + "/parameters", body.toString(), h);
                    JSONObject j = new JSONObject(r.body);
                    if (j.optInt("resultCode", -1) == 0) {
                        toast("已" + ("1".equals(content) ? "打开" : "关闭"));
                        handler.postDelayed(new Runnable() {
                            public void run() { reloadDevice(id, devName, true); }
                        }, 900);
                    } else {
                        toast("控制失败: " + r.body);
                        rollbackCtrl(id, pname, ctrlIdx, prevOn, isLock, st, btn);
                    }
                } catch (Exception e) {
                    toast("控制异常: " + e);
                    rollbackCtrl(id, pname, ctrlIdx, prevOn, isLock, st, btn);
                }
            }
        });
    }

    /** 控制失败：恢复界面状态与本地控制项数值，并重新读取设备真实参数 */
    void rollbackCtrl(final String id, final String pname, final int ctrlIdx, final boolean prevOn, final boolean isLock, final TextView st, final TextView btn) {
        runOnUiThread(new Runnable() {
            public void run() {
                if (ctrlIdx >= 0 && ctrlIdx < curCtrls.size() && curCtrls.get(ctrlIdx)[0].equals(pname)) {
                    curCtrls.get(ctrlIdx)[1] = prevOn ? "1" : "0";
                }
                applyCtrlUi(st, btn, isLock, prevOn);
            }
        });
        reloadDevice(id, curName, true);
    }

    // ---------------- helpers ----------------

    java.util.HashMap<String, String> baseHeaders() {
        java.util.HashMap<String, String> h = new java.util.HashMap<String, String>();
        h.put("User-Agent", UA);
        h.put("version", VER);
        h.put("OS", "2");
        h.put("OSVersion", "12");
        h.put("language", "zh");
        h.put("HjqAppCategory", "Phone");
        h.put("phoneNumber", phone);
        h.put("seqId", "HJQA_" + phone + "_" + System.currentTimeMillis());
        if (!jsessionid.isEmpty()) {
            h.put("Cookie", "JSESSIONID=" + jsessionid);
            h.put("JSESSIONID", jsessionid);
        }
        return h;
    }

    String findCookie(Resp r, String key) {
        for (int i = 0; i < r.headers.size(); i++) {
            String line = r.headers.get(i);
            int idx = line.indexOf(key + "=");
            if (idx >= 0) {
                String v = line.substring(idx + key.length() + 1);
                int semi = v.indexOf(';');
                if (semi >= 0) v = v.substring(0, semi);
                return v.trim();
            }
        }
        return "";
    }

    static String md5(String s) throws Exception {
        return hex(MessageDigest.getInstance("MD5").digest(s.getBytes(StandardCharsets.UTF_8)));
    }

    static String sha1(String s) throws Exception {
        return hex(MessageDigest.getInstance("SHA-1").digest(s.getBytes(StandardCharsets.UTF_8)));
    }

    static String hex(byte[] b) {
        StringBuilder sb = new StringBuilder();
        for (byte x : b) sb.append(String.format("%02x", x & 0xff));
        return sb.toString();
    }

    static String aesHex(String s) throws Exception {
        // 与官方客户端一致的 16 字节密钥（原版误用了 18 字节的错误密钥，短信验证码必然解密失败）
        byte[] key = "CMCCHY1343CLKEBZ".getBytes(StandardCharsets.UTF_8);
        Cipher c = Cipher.getInstance("AES/ECB/PKCS5Padding");
        c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "AES"));
        return hex(c.doFinal(s.getBytes(StandardCharsets.UTF_8))).toUpperCase();
    }

    // ---------------- http ----------------

    static class Resp {
        int code;
        String body = "";
        List<String> headers = new ArrayList<String>();
    }

    static class Http {
        static Resp get(String url, java.util.Map<String, String> headers) throws Exception {
            return request("GET", url, null, headers);
        }
        static Resp postJson(String url, String body, java.util.Map<String, String> headers) throws Exception {
            return request("POST", url, body, headers);
        }
        static Resp put(String url, String body, java.util.Map<String, String> headers) throws Exception {
            return request("PUT", url, body, headers);
        }
        static Resp delete(String url, java.util.Map<String, String> headers) throws Exception {
            return request("DELETE", url, null, headers);
        }
        static Resp request(String method, String url, String body, java.util.Map<String, String> headers) throws Exception {
            HttpURLConnection conn = (HttpURLConnection) new URL(url).openConnection();
            conn.setRequestMethod(method);
            conn.setConnectTimeout(15000);
            conn.setReadTimeout(20000);
            conn.setInstanceFollowRedirects(true);
            if (headers != null) {
                for (java.util.Map.Entry<String, String> e : headers.entrySet()) {
                    conn.setRequestProperty(e.getKey(), e.getValue());
                }
            }
            if (body != null) {
                conn.setDoOutput(true);
                conn.setRequestProperty("Content-Type", "application/json;charset=UTF-8");
                byte[] out = body.getBytes(StandardCharsets.UTF_8);
                conn.setFixedLengthStreamingMode(out.length);
                OutputStream os = conn.getOutputStream();
                os.write(out);
                os.close();
            }
            Resp r = new Resp();
            r.code = conn.getResponseCode();
            InputStream is = r.code >= 400 ? conn.getErrorStream() : conn.getInputStream();
            if (is != null) {
                BufferedReader br = new BufferedReader(new InputStreamReader(is, StandardCharsets.UTF_8));
                StringBuilder sb = new StringBuilder();
                String line;
                while ((line = br.readLine()) != null) sb.append(line);
                br.close();
                r.body = sb.toString();
            }
            java.util.Map<String, List<String>> hd = conn.getHeaderFields();
            if (hd != null) {
                for (java.util.Map.Entry<String, List<String>> e : hd.entrySet()) {
                    if (e.getKey() != null && e.getKey().equalsIgnoreCase("Set-Cookie") && e.getValue() != null) {
                        r.headers.addAll(e.getValue());
                    }
                }
            }
            conn.disconnect();
            return r;
        }
    }
}
