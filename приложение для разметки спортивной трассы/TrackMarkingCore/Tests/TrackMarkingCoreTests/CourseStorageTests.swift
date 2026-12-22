import Foundation
import TrackMarkingCore
import XCTest

/// Изолированные проверки хранилища с отдельным временным каталогом для каждого теста.
final class CourseStorageTests: XCTestCase {
    private enum FixtureError: Error { case invalidParameters }

    func testCompletedCourseReloadsFromDiskWithAllData() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try completedCourse()
        try await CourseStorage(directory: directory).save(original)

        let reopened = CourseStorage(directory: directory)
        let summaries = try await reopened.summaries()
        let restored = try await reopened.load(id: original.id)

        XCTAssertEqual(summaries, [original.summary])
        XCTAssertEqual(restored, original)
        XCTAssertEqual(restored.segments.map(\.id), [0, 1])
        XCTAssertEqual(restored.segments.map { $0.coordinates.count }, [2, 2])
        XCTAssertEqual(restored.obstacles.map(\.number), [1, 2])
        XCTAssertEqual(restored.obstacles[0].photo, Data([0, 255, 2]))
        XCTAssertNil(restored.obstacles[1].photo)
        XCTAssertEqual(restored.checkpointCount, 3)
        XCTAssertEqual(restored.checkpoint(at: 2)?.segmentID, 0)
        let afterGap = try XCTUnwrap(restored.checkpoint(at: 3))
        XCTAssertEqual(afterGap.segmentID, 1)
        XCTAssertEqual(afterGap.distanceMeters, 30)
        XCTAssertGreaterThan(afterGap.coordinate.longitude, 0.004)
        XCTAssertLessThan(afterGap.coordinate.longitude, 0.0042)
        XCTAssertNil(restored.checkpoint(at: 4))
    }

    func testRetryDoesNotDuplicateCourseOrRevertPhotoAttachedAfterSave() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let course = try completedCourse()
        let storage = CourseStorage(directory: directory)

        try await storage.save(course)
        try await storage.attachPhoto(Data([7, 8]), toObstacle: 2, inCourse: course.id)
        try await storage.save(course)

        let reopened = CourseStorage(directory: directory)
        let summaries = try await reopened.summaries()
        let restored = try await reopened.load(id: course.id)
        XCTAssertEqual(summaries, [course.summary])
        XCTAssertEqual(restored.obstacles[0].photo, Data([0, 255, 2]))
        XCTAssertEqual(restored.obstacles[1].photo, Data([7, 8]))
    }

    func testIncompleteStagingDirectoryIsNotListed() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let course = try completedCourse()
        let staging = directory.appendingPathComponent(".staging-\(course.id.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try JSONEncoder().encode(course.summary).write(to: staging.appendingPathComponent("summary.json"))

        let summaries = try await CourseStorage(directory: directory).summaries()
        XCTAssertTrue(summaries.isEmpty)
    }

    /// Проверяет запасной путь через полную запись и быстрый путь по исправной сводке.
    func testListReadsFullCourseOnlyWhenSummaryIsUnusable() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let course = try completedCourse()
        let storage = CourseStorage(directory: directory)
        try await storage.save(course)
        let folder = directory.appendingPathComponent(course.id.uuidString)
        let summaryFile = folder.appendingPathComponent("summary.json")
        let validSummary = try Data(contentsOf: summaryFile)

        try FileManager.default.removeItem(at: summaryFile)
        let missing = try await storage.summaries()
        XCTAssertEqual(missing, [course.summary])
        XCTAssertFalse(FileManager.default.fileExists(atPath: summaryFile.path))

        let otherSummary = try JSONEncoder().encode(completedCourse().summary)
        for invalidSummary in [Data("invalid".utf8), otherSummary] {
            try invalidSummary.write(to: summaryFile)
            let recovered = try await storage.summaries()
            XCTAssertEqual(recovered, [course.summary])
            XCTAssertEqual(try Data(contentsOf: summaryFile), invalidSummary)
        }

        try validSummary.write(to: summaryFile)
        try Data("invalid".utf8).write(to: folder.appendingPathComponent("course.plist"))
        let fromIndex = try await storage.summaries()
        XCTAssertEqual(fromIndex, [course.summary])

        try FileManager.default.removeItem(at: summaryFile)
        do {
            _ = try await storage.summaries()
            XCTFail("An unreadable course cannot replace a missing summary")
        } catch is DecodingError {
            // The full course could not be decoded.
        }
    }

    func testAttachPhotoFindsObstacleByNumberInReorderedSavedCourse() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let course = try completedCourse()
        let storage = CourseStorage(directory: directory)
        try await storage.save(course)
        let file = directory.appendingPathComponent(course.id.uuidString).appendingPathComponent("course.plist")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), options: [], format: nil)
        var payload = try XCTUnwrap(plist as? [String: Any])
        let obstacles = try XCTUnwrap(payload["obstacles"] as? [[String: Any]])
        payload["obstacles"] = Array(obstacles.reversed())
        try PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0).write(to: file)

        let newPhoto = Data([7, 8])
        try await storage.attachPhoto(newPhoto, toObstacle: 2, inCourse: course.id)
        let restored = try await storage.load(id: course.id)
        XCTAssertEqual(restored.obstacles.map(\.number), [2, 1])
        XCTAssertEqual(restored.obstacles[0].photo, newPhoto)
        XCTAssertEqual(restored.obstacles[1].photo, course.obstacles[0].photo)
    }

    /// Проверяет компактное хранение, когда один GPS-отрезок пересекает очень много отметок.
    func testTinySpeedDoesNotRequireOneStoredRecordPerCheckpoint() throws {
        let course = try completedCourse(speed: "1e-20", minutes: String(Int.max))
        XCTAssertEqual(course.checkpointCount, Int.max)
        XCTAssertEqual(course.checkpoint(at: Int.max)?.segmentID, 0)
        let markers = course.checkpointMapMarkers()
        XCTAssertEqual(markers.count, 1)
        XCTAssertEqual(markers.first?.firstMinute, 1)
        XCTAssertEqual(markers.first?.lastMinute, Int.max)
        XCTAssertLessThan(try PropertyListEncoder().encode(course).count, 10_000)
    }

    private func completedCourse(speed: String = "10", minutes: String = "5") throws -> SavedCourse {
        let input = CourseInput(name: "Лесная трасса", distance: "32", minutes: minutes, seconds: "15", speed: speed)
        guard case .valid(let parameters) = input.validate() else {
            throw FixtureError.invalidParameters
        }
        var route = RouteRecording(startedAt: 100)
        route.accept(fix(longitude: 0, time: 101), at: 101)
        route.accept(fix(longitude: 0.0002, time: 102), at: 102)
        _ = try XCTUnwrap(route.markObstacle(at: 102))
        XCTAssertTrue(route.attachPhoto(Data([0, 255, 2]), toObstacle: 1))
        route.accept(fix(longitude: 0.004, time: 132), at: 132)
        route.accept(fix(longitude: 0.0042, time: 133), at: 133)
        _ = try XCTUnwrap(route.markObstacle(at: 133))
        return SavedCourse(parameters: parameters, route: route, finishedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    private func fix(longitude: Double, time: Double) -> RouteFix {
        RouteFix(coordinate: RouteCoordinate(latitude: 0, longitude: longitude), accuracyMeters: 3, elapsedTime: time)
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("trackmarking-tests-\(UUID())", isDirectory: true)
    }
}
