import Foundation

/// `/upload_data` 的单条读数（字段名、单位、时间语义与 IC-002 §8 一致）。
public struct UploadReading: Equatable {
    public let devId: String
    public let time: Int64
    public let temperature: Double
    public let humidity: Double

    public init(devId: String, time: Int64, temperature: Double, humidity: Double) {
        self.devId = devId
        self.time = time
        self.temperature = temperature
        self.humidity = humidity
    }
}

public struct UploadRequest: Equatable {
    public let phone: String
    public let mac: String
    public let readings: [UploadReading]

    public init(phone: String, mac: String, readings: [UploadReading]) {
        self.phone = phone
        self.mac = mac
        self.readings = readings
    }
}

/// 请求体组装：只做字段与结构，不再做单位换算（入队前已是 ℃/%RH）。
public enum UploadPayloadBuilder {
    /// 空读数集不产生请求体（与 Android `UploadPayload.build` 一致）。
    public static func make(phone: String, mac: String, rows: [UploadOutboxRow]) -> UploadRequest? {
        guard !rows.isEmpty else { return nil }
        let readings = rows.map {
            UploadReading(
                devId: $0.deviceId,
                time: $0.time,
                temperature: $0.temperature,
                humidity: $0.humidity
            )
        }
        return UploadRequest(phone: phone, mac: mac, readings: readings)
    }

    public static func make(phone: String, mac: String, readings: [UploadReading]) -> UploadRequest? {
        guard !readings.isEmpty else { return nil }
        return UploadRequest(phone: phone, mac: mac, readings: readings)
    }

    /// 确定性 JSON（键排序）：`{"mac":…,"phone":…,"readings":[{"devId":…,"humidity":…,"temperature":…,"time":…}]}`。
    /// 数值保持 ℃/%RH，不二次缩放；不追加 token/Authorization。
    public static func jsonData(_ request: UploadRequest) -> Data? {
        let readings: [[String: Any]] = request.readings.map { reading in
            return [
                "devId": reading.devId,
                "time": reading.time,
                "temperature": reading.temperature,
                "humidity": reading.humidity
            ]
        }
        let object: [String: Any] = [
            "phone": request.phone,
            "mac": request.mac,
            "readings": readings
        ]
        guard JSONSerialization.isValidJSONObject(object) else { return nil }
        return try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    public static func jsonString(_ request: UploadRequest) -> String? {
        guard let data = jsonData(request) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// 一次上传尝试的结果（由传输层分类，分类规则见 `UploadResultClassifier`）。
public struct UploadAttemptResult: Equatable {
    public let outcome: UploadOutcome
    public let httpStatus: Int?
    public let errorDescription: String?

    public init(outcome: UploadOutcome, httpStatus: Int?, errorDescription: String?) {
        self.outcome = outcome
        self.httpStatus = httpStatus
        self.errorDescription = errorDescription
    }

    public static func http(status: Int) -> UploadAttemptResult {
        return UploadAttemptResult(
            outcome: UploadResultClassifier.classify(statusCode: status),
            httpStatus: status,
            errorDescription: nil
        )
    }

    public static func networkFailure(_ description: String) -> UploadAttemptResult {
        return UploadAttemptResult(outcome: .retryable, httpStatus: nil, errorDescription: description)
    }
}

/// HTTP 状态/异常分类（与 Android `UploadResult` 一致）：
/// 2xx → accepted；401/403 → authRejected；408/429 → retryable；其他 4xx → requestRejected；
/// 5xx/无状态/网络/解析异常 → retryable。
public enum UploadResultClassifier {
    public static func classify(statusCode: Int?) -> UploadOutcome {
        guard let status = statusCode else { return .retryable }
        switch status {
        case 200...299:
            return .accepted
        case 401, 403:
            return .authRejected
        case 408, 429:
            return .retryable
        case 400...499:
            return .requestRejected
        case 500...599:
            return .retryable
        default:
            return .retryable
        }
    }
}
