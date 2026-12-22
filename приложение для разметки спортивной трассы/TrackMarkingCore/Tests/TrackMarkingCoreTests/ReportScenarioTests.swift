import Foundation
@testable import TrackMarkingCore
import XCTest

/// Воспроизводимые наборы данных и контрольные примеры раздела РПЗ о тестировании.
final class ReportScenarioTests: XCTestCase {
    /// Для каждого класса ввода меняет одно поле допустимой формы и проверяет результат.
    func testInputClassesAndBoundaries() {
        let baseline = CourseInput(name: "Кросс", distance: "3420", minutes: "6", seconds: "0", speed: "570")
        let cases: [(WritableKeyPath<CourseInput, String>, String, KeyPath<CourseValidationErrors, Bool>?)] = [
            (\.name, "", \.name), (\.name, "  ", \.name), (\.name, "Кросс", nil),
            (\.distance, "-1", \.distance), (\.distance, "0", \.distance), (\.distance, "0,1", nil),
            (\.speed, "-1", \.speed), (\.speed, "0", \.speed), (\.speed, "0,1", nil),
            (\.minutes, "-1", \.minutes), (\.minutes, "0", \.zeroTime),
            (\.seconds, "-1", \.seconds), (\.seconds, "0", nil), (\.seconds, "1", nil),
            (\.seconds, "58", nil), (\.seconds, "59", nil), (\.seconds, "60", \.seconds)
        ]
        for (field, value, error) in cases {
            var input = baseline
            input[keyPath: field] = value
            switch (input.validate(), error) {
            case (.valid, nil): break
            case (.invalid(let errors), .some(let flag)): XCTAssertTrue(errors[keyPath: flag])
            default: XCTFail("Unexpected result for \(input)")
            }
        }
        var shortest = baseline
        shortest.minutes = "0"
        shortest.seconds = "1"
        guard case .valid = shortest.validate() else { return XCTFail("One second is valid") }
    }

    /// Проверяет отметку на финише, границы минут и исходы поиска достигнутой точки.
    func testFinishAndSearchDecisions() {
        let course = CourseParameters(name: "Кросс", distanceMeters: 3420, normativeMinutes: 6, normativeSeconds: 0, speedMetersPerMinute: 570)
        let points = Array(minuteCheckpoints(for: course))
        XCTAssertEqual(points.map(\.minute), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(points.map(\.distanceMeters), [570, 1140, 1710, 2280, 2850, 3420])
        let plan = MinuteCheckpointPlan(course: course)
        XCTAssertNil(plan.checkpoint(at: 0))
        XCTAssertNil(plan.checkpoint(at: 7))
        XCTAssertEqual(plan.lastReached(at: 569, after: 0), 0)
        XCTAssertEqual(plan.lastReached(at: 2280, after: 0), 4)
        XCTAssertEqual(plan.lastReached(at: 3420, after: 5), 6)
        XCTAssertEqual(plan.lastReached(at: 3500, after: 6), 6)
    }

    func testCheckpointBeyondDecimalRange() {
        let course = CourseParameters(name: "Кросс", distanceMeters: 1e200, normativeMinutes: 2, normativeSeconds: 0, speedMetersPerMinute: 1e200)
        let plan = MinuteCheckpointPlan(course: course)
        XCTAssertEqual(plan.checkpoint(at: 1)?.distanceMeters, 1e200)
        XCTAssertNil(plan.checkpoint(at: 2))
    }

    /// Обычный файл на месте родительского каталога воспроизводит отказ записи.
    func testSaveFailureInIsolatedDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data([1]).write(to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let params = CourseParameters(name: "Кросс", distanceMeters: 3420, normativeMinutes: 6, normativeSeconds: 0, speedMetersPerMinute: 570)
        let course = SavedCourse(parameters: params, route: RouteRecording(startedAt: 0))
        do {
            try await CourseStorage(directory: root.appendingPathComponent("Walks")).save(course)
            XCTFail("Storage must report a write failure")
        } catch {
            XCTAssertEqual(try Data(contentsOf: root), Data([1]))
        }
    }
}
