import XCTest
@testable import SpaceField

final class GeometryTests: XCTestCase {
    private let values = ["0", "0", "4", "0", "1", "2", "1", "4"]

    func testHeadingIsOptionalAndNeverWrappedFromInvalidInput() {
        XCTAssertNil(Compass.direction(nil))
        for value: Double in [-1, 360.1, .nan, .infinity, -.infinity] {
            XCTAssertNil(Compass.direction(value))
        }
        XCTAssertEqual(Compass.direction(0), "北")
        XCTAssertEqual(Compass.direction(360), "北")
    }

    func testDirectionNamesAndBoundaries() {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        for i in names.indices {
            let boundary = Double(i) * 45 + 22.5
            XCTAssertEqual(Compass.direction(boundary.nextDown), names[i])
            XCTAssertEqual(Compass.direction(boundary), names[(i + 1) % names.count])
            XCTAssertEqual(Compass.direction(boundary.nextUp), names[(i + 1) % names.count])
        }
    }

    func testMissingOrMalformedInputHasNoIntersection() {
        XCTAssertEqual(LineDemo().outcome, .incomplete)
        var demo = LineDemo(coordinates: values)
        for index in values.indices {
            demo.coordinates[index] = " "
            XCTAssertEqual(demo.outcome, .incomplete)
            demo.coordinates[index] = values[index]
        }
        for value in ["1米", "0x4", "∞", "NaN", "1,000", "1.2.3", "10001"] {
            demo.coordinates[6] = value
            XCTAssertEqual(demo.outcome, .invalidCoordinate)
        }
    }

    func testCandidateIsOnInfiniteLinesWithNoInventedError() {
        let expected = LineDemo.Point(x: 1, y: 0)
        var demo = LineDemo(coordinates: values)
        XCTAssertEqual(demo.outcome, .candidate(point: expected, maxShift: nil))
        demo.coordinates[4] = "−1"
        demo.coordinates[6] = " -1 "
        XCTAssertEqual(demo.outcome, .candidate(point: .init(x: -1, y: 0), maxShift: nil))
    }

    func testErrorEstimateIsOptionalAndCanBlockUnstableResults() {
        var demo = LineDemo(coordinates: values, radius: "0.01")
        guard case let .candidate(_, maxShift?) = demo.outcome else {
            return XCTFail("应给出考虑端点误差的交点偏移上界")
        }
        XCTAssertGreaterThan(maxShift, 0.04)
        XCTAssertLessThan(maxShift, 0.041)
        demo.radius = "1"
        XCTAssertEqual(demo.outcome, .uncertain)
        for value in ["−1", "一", "nan", "0.0000001", "10001"] {
            demo.radius = value
            XCTAssertEqual(demo.outcome, .invalidError)
        }
    }

    func testDegenerateAndNearlyParallelLinesHaveDistinctReasons() {
        var demo = LineDemo(coordinates: ["0", "0", "4", "0", "1", "2", "3", "2"])
        XCTAssertEqual(demo.outcome, .parallel)
        demo.coordinates[7] = "2.001"
        XCTAssertEqual(demo.outcome, .nearParallel)
        demo.coordinates[5] = "0"
        demo.coordinates[7] = "0"
        XCTAssertEqual(demo.outcome, .coincident)
        demo.coordinates[6] = "1"
        XCTAssertEqual(demo.outcome, .tooShort)
    }
}
