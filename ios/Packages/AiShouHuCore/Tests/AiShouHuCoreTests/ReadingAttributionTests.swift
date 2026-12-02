import XCTest
@testable import AiShouHuCore

/// MQTT 入站批量载荷严格归因（IOS-MQTT-01 / IC-002 §7）。
final class ReadingAttributionTests: XCTestCase {
    private let ids = ["01020304", "A1B2C3D4"]

    func testAttributesByBoundOrder() throws {
        let result = ReadingAttribution.attribute(
            payload: "1700000000:30.0,-5.0:55.0,60.0",
            boundSensorIds: ids
        )
        let batch = try XCTUnwrap(result.batch)
        XCTAssertEqual(batch.timeSeconds, 1_700_000_000)
        XCTAssertEqual(batch.readings.map { $0.devId }, ids)
        XCTAssertEqual(batch.readings.map { $0.temperature }, [30.0, -5.0])
        XCTAssertEqual(batch.readings.map { $0.humidity }, [55.0, 60.0])
    }

    func testIgnoresExtraTrailingSegmentsLikeAndroid() throws {
        let result = ReadingAttribution.attribute(
            payload: "10:20.0:30.0:ignored:tail",
            boundSensorIds: ["01020304"]
        )
        XCTAssertEqual(try XCTUnwrap(result.batch).readings.count, 1)
    }

    func testRejectsMissingOrInvalidTime() {
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0", boundSensorIds: ids).rejection?.reason,
            .invalidTime
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "abc:20.0:30.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .invalidTime
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "0:20.0:30.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .invalidTime
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "-5:20.0:30.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .invalidTime
        )
    }

    func testRejectsEmptySeries() {
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10::30.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .emptySeries
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0:", boundSensorIds: ["01020304"]).rejection?.reason,
            .emptySeries
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10: :30.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .emptySeries
        )
    }

    func testRejectsInvalidOrNonFiniteNumbers() {
        for series in ["20.0,abc", "20.0,,30.0", "nan,20.0", "inf,20.0", "20.0, 30.0, x"] {
            XCTAssertEqual(
                ReadingAttribution.attribute(payload: "10:\(series):30.0", boundSensorIds: ["01020304", "A1B2C3D4", "0A0B0C0D"]).rejection?.reason,
                .invalidNumber,
                "series=\(series)"
            )
        }
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0:30.0,abc", boundSensorIds: ["01020304", "A1B2C3D4"]).rejection?.reason,
            .invalidNumber
        )
    }

    func testRejectsCountMismatchInsteadOfTruncating() {
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0,21.0:30.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .countMismatch
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0:30.0", boundSensorIds: ids).rejection?.reason,
            .countMismatch
        )
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0:30.0,40.0", boundSensorIds: ["01020304"]).rejection?.reason,
            .countMismatch
        )
    }

    func testRejectsWithoutBoundDevices() {
        XCTAssertEqual(
            ReadingAttribution.attribute(payload: "10:20.0:30.0", boundSensorIds: []).rejection?.reason,
            .noBoundDevice
        )
    }

    func testAllowsSpacesAfterCommas() throws {
        let result = ReadingAttribution.attribute(
            payload: "10:20.0, 21.5:30.0, 40.0",
            boundSensorIds: ["01020304", "A1B2C3D4"]
        )
        XCTAssertEqual(try XCTUnwrap(result.batch).readings.map { $0.temperature }, [20.0, 21.5])
    }

    func testRejectedResultCarriesNoBatch() {
        let result = ReadingAttribution.attribute(payload: "bad", boundSensorIds: ids)
        XCTAssertNil(result.batch)
        XCTAssertNotNil(result.rejection)
    }
}
