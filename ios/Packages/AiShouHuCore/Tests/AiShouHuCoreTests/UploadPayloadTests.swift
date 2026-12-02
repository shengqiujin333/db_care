import XCTest
@testable import AiShouHuCore

/// `/upload_data` 载荷与 HTTP 分类（IOS-UPL-01）。
final class UploadPayloadTests: XCTestCase {

    func testBuildsRequestFromOutboxRowsWithoutRescaling() throws {
        let rows = [
            UploadOutboxRow(deviceId: "01020304", time: 1_700_000_000, temperature: 23.1, humidity: 36.0, attempts: 0, nextAttemptAt: 0),
            UploadOutboxRow(deviceId: "A1B2C3D4", time: 1_700_000_000, temperature: -5.0, humidity: 60.0, attempts: 3, nextAttemptAt: 9)
        ]
        let request = try XCTUnwrap(UploadPayloadBuilder.make(phone: "13800000000", mac: "A1B2C3D4E5F6", rows: rows))
        XCTAssertEqual(request.phone, "13800000000")
        XCTAssertEqual(request.mac, "A1B2C3D4E5F6")
        XCTAssertEqual(request.readings.map { $0.devId }, ["01020304", "A1B2C3D4"])
        XCTAssertEqual(request.readings.map { $0.time }, [1_700_000_000, 1_700_000_000])
        XCTAssertEqual(request.readings.map { $0.temperature }, [23.1, -5.0])
        XCTAssertEqual(request.readings.map { $0.humidity }, [36.0, 60.0])
    }

    func testEmptyRowsProduceNoRequest() {
        XCTAssertNil(UploadPayloadBuilder.make(phone: "1", mac: "m", rows: []))
        XCTAssertNil(UploadPayloadBuilder.make(phone: "1", mac: "m", readings: []))
    }

    func testJsonUsesExactFieldNamesAndTypes() throws {
        let request = UploadRequest(
            phone: "13800000000",
            mac: "A1B2C3D4E5F6",
            readings: [
                UploadReading(devId: "01020304", time: 1_700_000_000, temperature: 23.1, humidity: 36.0),
                UploadReading(devId: "A1B2C3D4", time: 1_700_000_001, temperature: -5.0, humidity: 60.0)
            ]
        )
        let data = try XCTUnwrap(UploadPayloadBuilder.jsonData(request))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(["phone", "mac", "readings"]))
        XCTAssertEqual(object["phone"] as? String, "13800000000")
        XCTAssertEqual(object["mac"] as? String, "A1B2C3D4E5F6")
        let readings = try XCTUnwrap(object["readings"] as? [[String: Any]])
        XCTAssertEqual(readings.count, 2)
        XCTAssertEqual(Set(readings[0].keys), Set(["devId", "time", "temperature", "humidity"]))
        XCTAssertEqual(readings[0]["devId"] as? String, "01020304")
        XCTAssertEqual((readings[0]["time"] as? NSNumber)?.int64Value, 1_700_000_000)
        XCTAssertEqual(try XCTUnwrap(readings[0]["temperature"] as? Double), 23.1, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(readings[0]["humidity"] as? Double), 36.0, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(readings[1]["temperature"] as? Double), -5.0, accuracy: 0.0001)
    }

    func testNoAuthorizationOrTokenFields() throws {
        let request = UploadRequest(
            phone: "1",
            mac: "m",
            readings: [UploadReading(devId: "01020304", time: 1, temperature: 1, humidity: 2)]
        )
        let json = try XCTUnwrap(UploadPayloadBuilder.jsonString(request)).lowercased()
        XCTAssertFalse(json.contains("authorization"))
        XCTAssertFalse(json.contains("token"))
        XCTAssertFalse(json.contains("signature"))
    }

    func testHttpClassificationMatchesAndroid() {
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 200), .accepted)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 204), .accepted)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 401), .authRejected)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 403), .authRejected)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 400), .requestRejected)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 404), .requestRejected)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 408), .retryable)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 429), .retryable)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 500), .retryable)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 503), .retryable)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: nil), .retryable)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 302), .retryable)

        XCTAssertEqual(UploadAttemptResult.http(status: 401).outcome, .authRejected)
        XCTAssertEqual(UploadAttemptResult.networkFailure("timeout").httpStatus, nil)
        XCTAssertEqual(UploadAttemptResult.networkFailure("timeout").outcome, .retryable)
    }
}
