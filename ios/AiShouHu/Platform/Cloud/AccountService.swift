import AiShouHuCore
import Foundation

/// 账户 HTTP 客户端：与 Android `ApiService` 相同的路径与 JSON 字段。
/// 只按 HTTP 2xx 判定成功；不解析未证实的响应体，不记录手机号/密码。
final class AccountService {
    static let shared = AccountService()

    private let session: URLSession
    private let baseURL: URL

    init(baseURL: URL = URL(string: CloudConfig.httpBaseURL) ?? URL(fileURLWithPath: "/"), session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session = session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = CloudConfig.requestTimeoutSeconds
            configuration.timeoutIntervalForResource = CloudConfig.resourceTimeoutSeconds
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    func sendVerificationCode(phone: String, completion: @escaping (Bool) -> Void) {
        post(path: "/sendVerificationCode", body: ["phoneNumber": phone]) { success in
            completion(success)
        }
    }

    func verifyCode(phone: String, code: String, completion: @escaping (Bool) -> Void) {
        post(path: "/verifyCode", body: ["phoneNumber": phone, "code": code]) { success in
            completion(success)
        }
    }

    func register(phone: String, password: String, completion: @escaping (Bool) -> Void) {
        post(path: "/register", body: ["phoneNumber": phone, "password": password]) { success in
            completion(success)
        }
    }

    func login(phone: String, password: String, completion: @escaping (Bool) -> Void) {
        post(path: "/login", body: ["phoneNumber": phone, "password": password]) { success in
            completion(success)
        }
    }

    func setMac(phone: String, mac: String, completion: @escaping (Bool) -> Void) {
        post(path: "/setmac", body: ["phoneNumber": phone, "macAddress": mac]) { success in
            completion(success)
        }
    }

    private func post(path: String, body: [String: String], completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: path, relativeTo: baseURL),
              let data = try? JSONSerialization.data(withJSONObject: body, options: []) else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        let task = session.dataTask(with: request) { _, response, _ in
            let http = response as? HTTPURLResponse
            let success = http.map { (200...299).contains($0.statusCode) } ?? false
            DispatchQueue.main.async { completion(success) }
        }
        task.resume()
    }
}
