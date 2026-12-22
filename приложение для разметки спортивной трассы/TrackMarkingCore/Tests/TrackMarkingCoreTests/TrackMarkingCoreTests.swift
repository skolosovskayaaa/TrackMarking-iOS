import TrackMarkingCore
import XCTest

/// Проверки ввода параметров и планового расчёта без подключения GPS.
final class TrackMarkingCoreTests: XCTestCase {
    // Базовый допустимый ввод, который отдельные тесты изменяют по одному правилу.
    private let valid = CourseInput(
        name: "  Лесная трасса  ", distance: "250", minutes: "3", seconds: "0", speed: "100"
    )

    func testValidInputTrimsNameAndParsesParameters() throws {
        let course = try parameters(valid)

        XCTAssertEqual(course.name, "Лесная трасса")
        XCTAssertEqual(course.distanceMeters, 250)
        XCTAssertEqual(course.normativeMinutes, 3)
        XCTAssertEqual(course.normativeSeconds, 0)
        XCTAssertEqual(course.speedMetersPerMinute, 100)
    }

    func testDecimalCommaAndPointAreEquivalent() throws {
        var comma = valid
        comma.distance = "250,5"
        comma.speed = "100,25"
        var point = comma
        point.distance = "250.5"
        point.speed = "100.25"

        XCTAssertEqual(try parameters(comma), try parameters(point))
    }

    func testInvalidFieldsAreReportedTogether() throws {
        let input = CourseInput(name: " \t", distance: "0", minutes: "-1", seconds: "60", speed: "-10")
        let issues = try errors(input)

        XCTAssertTrue(issues.name)
        XCTAssertTrue(issues.distance)
        XCTAssertTrue(issues.minutes)
        XCTAssertTrue(issues.seconds)
        XCTAssertTrue(issues.speed)
        XCTAssertFalse(issues.zeroTime)
    }

    func testZeroTimeIsRejectedButFiftyNineSecondsAreValid() throws {
        var input = valid
        input.minutes = "0"
        XCTAssertTrue(try errors(input).zeroTime)

        input.seconds = "59"
        XCTAssertEqual(try parameters(input).normativeSeconds, 59)
        XCTAssertTrue(Array(minuteCheckpoints(for: try parameters(input))).isEmpty)
    }

    func testNonFiniteNumbersAndFractionalTimeAreRejected() throws {
        var input = valid
        input.distance = "NaN"
        input.speed = "1e309"
        input.minutes = "1.5"
        input.seconds = "3,5"
        let issues = try errors(input)

        XCTAssertTrue(issues.distance)
        XCTAssertTrue(issues.speed)
        XCTAssertTrue(issues.minutes)
        XCTAssertTrue(issues.seconds)
    }

    func testExampleIncludesOnlyOneHundredAndTwoHundredMeters() throws {
        let checkpoints = Array(minuteCheckpoints(for: try parameters(valid)))

        XCTAssertEqual(checkpoints.map(\.minute), [1, 2])
        XCTAssertEqual(checkpoints.map(\.distanceMeters), [100, 200])
    }

    func testTimeLimitCountsOnlyCompleteMinutes() throws {
        var input = valid
        input.distance = "500"
        input.minutes = "2"
        input.seconds = "59"

        let checkpoints = Array(minuteCheckpoints(for: try parameters(input)))
        XCTAssertEqual(checkpoints.map(\.minute), [1, 2])
    }

    /// Дробный порог третьей минуты совпадает с финишем и входит в план.
    func testCheckpointAtDecimalDistanceLimitIsIncluded() throws {
        var input = valid
        input.distance = "0,3"
        input.speed = "0,1"
        input.minutes = "4"

        let checkpoints = Array(minuteCheckpoints(for: try parameters(input)))
        XCTAssertEqual(checkpoints.map(\.minute), [1, 2, 3])
        XCTAssertEqual(try XCTUnwrap(checkpoints.last).distanceMeters, 0.3, accuracy: 1e-12)
    }

    private func parameters(_ input: CourseInput) throws -> CourseParameters {
        guard case .valid(let course) = input.validate() else {
            XCTFail("Expected valid course parameters")
            throw UnexpectedValidationResult()
        }
        return course
    }

    private func errors(_ input: CourseInput) throws -> CourseValidationErrors {
        guard case .invalid(let issues) = input.validate() else {
            XCTFail("Expected validation errors")
            throw UnexpectedValidationResult()
        }
        return issues
    }

    private struct UnexpectedValidationResult: Error {}
}
