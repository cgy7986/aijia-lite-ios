import Foundation

/// 业务模型（对应原 SwiftUI 版 AppModel，改为回调式，不使用 async/await / Combine，兼容 iOS 10）。
/// 所有网络请求在后台线程执行，结果统一切回主线程通知 UI。
final class AppModel {

    static let shared = AppModel()

    private(set) var phone: String
    private(set) var jsessionid: String
    private(set) var apiKey: String
    private(set) var passId: String
    private(set) var devices: [DeviceItem] = []

    // MARK: - UI 回调（均在主线程触发）

    var onToast: ((String) -> Void)?
    var onAuthChanged: (() -> Void)?
    var onDevicesChanged: (() -> Void)?

    private let api = AijiaAPI()

    init() {
        let d = UserDefaults.standard
        phone = d.string(forKey: "phone") ?? ""
        jsessionid = d.string(forKey: "jsessionid") ?? ""
        apiKey = d.string(forKey: "apikey") ?? ""
        passId = d.string(forKey: "passid") ?? ""
    }

    var loggedIn: Bool { return !apiKey.isEmpty }

    // MARK: - 提示

    private func main(_ block: @escaping () -> Void) {
        DispatchQueue.main.async {
            block()
        }
    }

    func toast(_ s: String) {
        main { [weak self] in
            self?.onToast?(s)
        }
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(phone, forKey: "phone")
        d.set(jsessionid, forKey: "jsessionid")
        d.set(apiKey, forKey: "apikey")
        d.set(passId, forKey: "passid")
    }

    func logout() {
        apiKey = ""
        jsessionid = ""
        passId = ""
        devices = []
        let d = UserDefaults.standard
        d.removeObject(forKey: "apikey")
        d.removeObject(forKey: "jsessionid")
        d.removeObject(forKey: "passid")
        toast("已退出登录")
        main { [weak self] in
            self?.onAuthChanged?()
            self?.onDevicesChanged?()
        }
    }

    // MARK: - 公共请求头（对应 baseHeaders）

    func baseHeaders() -> [String: String] {
        var h: [String: String] = [
            "User-Agent": AijiaAPI.ua,
            "version": AijiaAPI.ver,
            "OS": "2",
            "OSVersion": "12",
            "language": "zh",
            "HjqAppCategory": "Phone",
            "phoneNumber": phone,
            "seqId": "HJQA_\(phone)_\(Int(Date().timeIntervalSince1970 * 1000))"
        ]
        if !jsessionid.isEmpty {
            h["Cookie"] = "JSESSIONID=\(jsessionid)"
            h["JSESSIONID"] = jsessionid
        }
        return h
    }

    // MARK: - 登录

    /// 密码登录：POST /base/user/passwdLogin
    /// authdata = sha1("fetion.com.cn:" + 密码)；virtualAuthdata = md5(密码)
    func passwdLogin(phone rawPhone: String, pwd rawPwd: String, completion: ((Bool) -> Void)? = nil) {
        let p = rawPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let pw = rawPwd.trimmingCharacters(in: .whitespacesAndNewlines)
        guard p.count >= 5, !pw.isEmpty else {
            toast("请输入手机号和密码")
            main { completion?(false) }
            return
        }
        phone = p
        toast("登录中...")
        let body: [String: Any] = [
            "userAccount": p,
            "authType": "10",
            "authdata": AijiaAPI.sha1("fetion.com.cn:" + pw),
            "virtualAuthdata": AijiaAPI.md5(pw)
        ]
        api.request("POST", AijiaAPI.loginBase + "/base/user/passwdLogin",
                    body: AijiaAPI.jsonString(body), headers: baseHeaders()) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("登录异常: \(e.localizedDescription)")
                self.main { completion?(false) }
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                let cookie = AijiaAPI.findCookie(r.headers, "JSESSIONID")
                guard j.str("code") == "1000000" else {
                    self.toast("登录失败: \(j.str("message")) (\(j.str("code")))")
                    self.main { completion?(false) }
                    return
                }
                self.jsessionid = cookie
                self.passId = j.obj("data").str("passId")
                self.save()
                self.toast("登录成功")
                self.main { completion?(true) }
                self.fetchApiKey()
            }
        }
    }

    /// 验证码：验证码为空时发送短信，否则用验证码登录。
    /// 两个接口的 phoneNumber 字段均为 AES/ECB/PKCS5Padding(密钥 CMCCHY1343CLKEBZ) 加密后的大写十六进制串。
    func smsAction(phone rawPhone: String, code rawCode: String, completion: ((Bool) -> Void)? = nil) {
        let p = rawPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard p.count >= 5 else {
            toast("请输入手机号")
            main { completion?(false) }
            return
        }
        let encrypted: String
        do {
            encrypted = try AijiaAPI.aesHex(p)
        } catch {
            toast("验证码请求异常: \(error.localizedDescription)")
            main { completion?(false) }
            return
        }

        if code.isEmpty {
            toast("发送验证码中...")
            api.request("POST", AijiaAPI.loginBase + "/login/user/uniAuth/sendSmsCode",
                        body: AijiaAPI.jsonString(["phoneNumber": encrypted]),
                        headers: baseHeaders()) { [weak self] result in
                guard let self = self else { return }
                switch result {
                case .failure(let e):
                    self.toast("验证码请求异常: \(e.localizedDescription)")
                case .success(let r):
                    let j = AijiaAPI.json(r.body)
                    if j.str("code") == "1000000" {
                        self.toast("验证码已发送，请查收短信")
                    } else {
                        self.toast("验证码发送失败: \(j.str("message")) (\(j.str("code")))")
                    }
                }
                self.main { completion?(false) }
            }
            return
        }

        phone = p
        toast("验证码登录中...")
        let body: [String: Any] = ["phoneNumber": encrypted, "smsCode": code]
        api.request("POST", AijiaAPI.loginBase + "/login/user/uniAuth/smsCodeLogin",
                    body: AijiaAPI.jsonString(body), headers: baseHeaders()) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("登录异常: \(e.localizedDescription)")
                self.main { completion?(false) }
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                let cookie = AijiaAPI.findCookie(r.headers, "JSESSIONID")
                guard j.str("code") == "1000000" else {
                    self.toast("登录失败: \(j.str("message")) (\(j.str("code")))")
                    self.main { completion?(false) }
                    return
                }
                self.jsessionid = cookie
                self.passId = j.obj("data").str("passId")
                self.save()
                self.toast("登录成功")
                self.main { completion?(true) }
                self.fetchApiKey()
            }
        }
    }

    /// 用 JSESSIONID 依次尝试各环境换取平台 API key
    func fetchApiKey() {
        tryFetchKey(envs: ["11", "20", "0", "1", "10", "2"], index: 0, last: "")
    }

    private func tryFetchKey(envs: [String], index: Int, last: String) {
        if index >= envs.count {
            toast("获取平台凭证失败: \(last)")
            return
        }
        let env = envs[index]
        var h = baseHeaders()
        h["API_KEY"] = "\(jsessionid):010108:\(env)"
        api.request("GET", AijiaAPI.base + "/espapi/cloud/json/loginByApp?cloudName=CMCC&keyType=0",
                    headers: h) { [weak self] result in
            guard let self = self else { return }
            var lastMsg = last
            switch result {
            case .failure(let e):
                lastMsg = e.localizedDescription
            case .success(let r):
                lastMsg = r.body
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) == 0 && !j.str("key").isEmpty {
                    self.apiKey = j.str("key")
                    self.save()
                    self.main { self.onAuthChanged?() }
                    self.loadDevices()
                    return
                }
            }
            self.tryFetchKey(envs: envs, index: index + 1, last: lastMsg)
        }
    }

    // MARK: - 设备列表

    /// 「刷新」按钮：先提示再加载
    func refreshDevices() {
        guard !apiKey.isEmpty else {
            toast("请先登录")
            return
        }
        toast("加载设备中...")
        loadDevices()
    }

    func loadDevices() {
        guard !apiKey.isEmpty else {
            toast("请先登录")
            return
        }
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let url = AijiaAPI.base + "/espapi/v3/cloud/json/family/devices/list?checkPersistent=true&getAndMuCamera=false&getHyRouter=false&getShared=true&isDescOrder=false&getSource=true&getSecurityDevice=false&getCategoryInfo=false&getSharedFamily=true"
        api.request("GET", url, headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("加载设备异常: \(e.localizedDescription)")
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) != 0 {
                    if j.int("resultCode", -1) == 2 {
                        self.apiKey = ""
                        UserDefaults.standard.removeObject(forKey: "apikey")
                        self.main { self.onAuthChanged?() }
                    }
                    self.toast("设备列表失败: \(r.body)")
                    return
                }
                let items = j.arr("devices").map { DeviceItem(json: $0) }
                self.devices = items
                self.main { self.onDevicesChanged?() }
            }
        }
    }

    // MARK: - 设备参数

    /// GET /espapi/v3/cloud/json/family/devices/parameters/get?deviceId=
    /// 返回 (控制项排序后, 只读参数)
    func fetchDeviceParameters(deviceId: String, completion: @escaping ((ctrls: [ControlItem], infos: [KV])?) -> Void) {
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let url = AijiaAPI.base + "/espapi/v3/cloud/json/family/devices/parameters/get?deviceId=" + deviceId
        api.request("GET", url, headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("参数读取异常: \(e.localizedDescription)")
                self.main { completion(nil) }
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                guard j.int("resultCode", -1) == 0 else {
                    self.toast("参数读取失败: \(r.body)")
                    self.main { completion(nil) }
                    return
                }
                let dev = j.arr("devices").first ?? [:]
                var ctrls: [ControlItem] = []
                var infos: [KV] = []
                for p in dev.arr("parameters") {
                    let n = p.str("name")
                    let v = p.str("value")
                    if n.isEmpty { continue }
                    if AijiaAPI.isControlParam(n, v) {
                        ctrls.append(ControlItem(name: n, value: v, label: AijiaAPI.labelFor(n)))
                    } else {
                        infos.append(KV(key: n, value: v))
                    }
                }
                ctrls.sort { a, b in
                    let ra = AijiaAPI.ctrlRank(a.label)
                    let rb = AijiaAPI.ctrlRank(b.label)
                    if ra != rb { return ra < rb }
                    return a.label < b.label
                }
                self.main { completion((ctrls, infos)) }
            }
        }
    }

    /// PUT /espapi/cloud/json/devices/{id}/parameters
    /// body: {"deviceId":"...","parameters":{"param":[{"name":"switch_1","content":"1"}]}}
    func sendControl(deviceId: String, param: String, value: String, completion: @escaping (Bool) -> Void) {
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let body: [String: Any] = [
            "parameters": ["param": [["name": param, "content": value]]],
            "deviceId": deviceId
        ]
        let url = AijiaAPI.base + "/espapi/cloud/json/devices/" + deviceId + "/parameters"
        api.request("PUT", url, body: AijiaAPI.jsonString(body), headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("控制异常: \(e.localizedDescription)")
                self.main { completion(false) }
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) == 0 {
                    self.toast("已" + (value == "1" ? "打开" : "关闭"))
                    self.main { completion(true) }
                } else {
                    self.toast("控制失败: \(r.body)")
                    self.main { completion(false) }
                }
            }
        }
    }

    /// PUT /espapi/cloud/json/devices/{id}  body: {"device":{"desc":"名称","newDevice":false}}
    func renameDevice(deviceId: String, newName: String, completion: @escaping (Bool) -> Void) {
        let nm = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nm.isEmpty else {
            toast("名称不能为空")
            main { completion(false) }
            return
        }
        toast("重命名中...")
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let devBody: [String: Any] = ["desc": nm, "newDevice": false]
        let body: [String: Any] = ["device": devBody]
        let url = AijiaAPI.base + "/espapi/cloud/json/devices/" + deviceId
        api.request("PUT", url, body: AijiaAPI.jsonString(body), headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("重命名异常: \(e.localizedDescription)")
                self.main { completion(false) }
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) == 0 {
                    self.toast("已重命名")
                    if let idx = self.devices.firstIndex(where: { $0.id == deviceId }) {
                        self.devices[idx].name = nm
                    }
                    self.main {
                        self.onDevicesChanged?()
                        completion(true)
                    }
                } else {
                    self.toast("重命名失败: \(r.body)")
                    self.main { completion(false) }
                }
            }
        }
    }

    // MARK: - 定时 / 倒计时

    /// GET /espapi/cloud/json/timeTask?deviceId=
    func fetchTimers(deviceId: String, completion: @escaping ([TimerTask]?) -> Void) {
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let url = AijiaAPI.base + "/espapi/cloud/json/timeTask?deviceId=" + deviceId
        api.request("GET", url, headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("定时读取异常: \(e.localizedDescription)")
                self.main { completion(nil) }
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                guard j.int("resultCode", -1) == 0 else {
                    self.toast("定时读取失败: \(r.body)")
                    self.main { completion(nil) }
                    return
                }
                var out: [TimerTask] = []
                for t in j.arr("timeTasks") {
                    let pv = t.arr("parameters").first?.str("value") ?? ""
                    let sch = AijiaAPI.parseSchedule(t)
                    out.append(TimerTask(
                        id: t.int("id"),
                        enabled: t.int("status", 1) == 1,
                        actOn: pv == "1",
                        timeText: sch.hm.isEmpty ? sch.desc : sch.hm,
                        desc: sch.desc,
                        raw: t
                    ))
                }
                self.main { completion(out) }
            }
        }
    }

    /// POST /espapi/cloud/json/timeTask
    func createTimer(deviceId: String, switchName: String, scheduleType: Int, schedule: String, value: String, completion: @escaping () -> Void) {
        toast("创建任务...")
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let body: [String: Any] = [
            "deviceId": deviceId,
            "name": "on",
            "scheduleType": scheduleType,
            "status": 1,
            "schedule": schedule,
            "taskType": 1,
            "parameters": [["name": switchName, "value": value]]
        ]
        api.request("POST", AijiaAPI.base + "/espapi/cloud/json/timeTask", body: AijiaAPI.jsonString(body), headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("创建异常: \(e.localizedDescription)")
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) == 0 {
                    self.toast("任务已创建")
                } else {
                    self.toast("创建失败: \(r.body)")
                }
            }
            self.main { completion() }
        }
    }

    /// PUT /espapi/cloud/json/timeTask/{id}：把原任务整体回传，仅改 status（1=启用，2=停用）
    func updateTimerStatus(task: TimerTask, status: Int, completion: @escaping () -> Void) {
        toast("更新定时...")
        var body = task.raw
        body["status"] = status
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let url = AijiaAPI.base + "/espapi/cloud/json/timeTask/\(task.id)"
        api.request("PUT", url, body: AijiaAPI.jsonString(body), headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("操作异常: \(e.localizedDescription)")
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) == 0 {
                    self.toast("定时已" + (status == 1 ? "启用" : "停用"))
                } else {
                    self.toast("操作失败: \(r.body)")
                }
            }
            self.main { completion() }
        }
    }

    /// DELETE /espapi/cloud/json/timeTask/{id}
    func deleteTimer(taskId: Int, completion: @escaping () -> Void) {
        var h = baseHeaders()
        h["API_KEY"] = apiKey
        let url = AijiaAPI.base + "/espapi/cloud/json/timeTask/\(taskId)"
        api.request("DELETE", url, headers: h) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e):
                self.toast("删除异常: \(e.localizedDescription)")
            case .success(let r):
                let j = AijiaAPI.json(r.body)
                if j.int("resultCode", -1) == 0 {
                    self.toast("已删除")
                } else {
                    self.toast("删除失败: \(r.body)")
                }
            }
            self.main { completion() }
        }
    }
}
