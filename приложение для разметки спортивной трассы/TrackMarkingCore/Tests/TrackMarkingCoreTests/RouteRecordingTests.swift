import Foundation
import TrackMarkingCore
import XCTest

/// Синтетические GPS-измерения для проверки сегментов, препятствий и контрольных точек.
final class RouteRecordingTests: XCTestCase {
    func testFirstFixAndMovementExtendOneSegment() {
        var route = RouteRecording(startedAt: 100)
        route.accept(fix(longitude: 0, time: 101), at: 101)
        XCTAssertEqual(route.distanceMeters, 0)
        XCTAssertEqual(route.startCoordinate, coordinate(longitude: 0))

        route.accept(fix(longitude: 0.0001, time: 102), at: 102)
        XCTAssertEqual(route.segments.map(\.coordinates), [[coordinate(longitude: 0), coordinate(longitude: 0.0001)]])
        XCTAssertEqual(route.latestCoordinate, coordinate(longitude: 0.0001))
        XCTAssertEqual(route.distanceMeters, 11.12, accuracy: 0.02)
    }

    /// Разрыв в измерениях должен создать отдельную линию без прироста расстояния через разрыв.
    func testLongGapStartsSeparateSegmentWithoutAddingDistanceAcrossGap() {
        var route = RouteRecording(startedAt: 100)
        route.accept(fix(longitude: 0, time: 101), at: 101)
        route.accept(fix(longitude: 0.0001, time: 102), at: 102)
        let distanceBeforeGap = route.distanceMeters

        route.accept(fix(longitude: 0.004, time: 132), at: 132)
        XCTAssertEqual(route.distanceMeters, distanceBeforeGap)
        XCTAssertEqual(route.segments.map(\.id), [0, 1])
        XCTAssertEqual(route.segments.map { $0.coordinates.count }, [2, 1])

        route.accept(fix(longitude: 0.0041, time: 133), at: 133)
        XCTAssertEqual(route.segments[1].coordinates, [coordinate(longitude: 0.004), coordinate(longitude: 0.0041)])
        XCTAssertEqual(route.distanceMeters, distanceBeforeGap + 11.12, accuracy: 0.02)
    }

    func testPoorAndStaleFixesAreIgnoredAndJitterKeepsSignalAlive() {
        var route = RouteRecording(startedAt: 100)
        route.accept(fix(longitude: 0, time: 99), at: 101)
        route.accept(fix(longitude: 0, time: 101), at: 107)
        route.accept(fix(longitude: 0, time: 106, accuracy: 21), at: 106)
        XCTAssertTrue(route.segments.isEmpty)

        route.accept(fix(longitude: 0, time: 107), at: 107)
        route.accept(fix(longitude: 1, time: 107), at: 108)
        route.accept(fix(longitude: 0.00001, time: 110), at: 110)
        XCTAssertEqual(route.segments[0].coordinates, [coordinate(longitude: 0)])
        XCTAssertFalse(route.signalTimedOut(at: 124))
        XCTAssertTrue(route.signalTimedOut(at: 125))
    }

    func testObstacleNeedsFreshFixAndKeepsNumberCoordinateAndDistance() throws {
        var route = RouteRecording(startedAt: 100)
        XCTAssertNil(route.markObstacle(at: 101))

        route.accept(fix(longitude: 0, time: 101), at: 101)
        let first = try XCTUnwrap(route.markObstacle(at: 101))
        route.accept(fix(longitude: 0.0001, time: 102), at: 102)
        let second = try XCTUnwrap(route.markObstacle(at: 107))
        XCTAssertNil(route.markObstacle(at: 107.01))

        XCTAssertEqual(route.obstacles.map(\.number), [1, 2])
        XCTAssertEqual(first.coordinate, coordinate(longitude: 0))
        XCTAssertEqual(first.distanceMeters, 0)
        XCTAssertEqual(second.coordinate, coordinate(longitude: 0.0001))
        XCTAssertEqual(second.distanceMeters, route.distanceMeters)
    }

    func testObstacleUsesLatestUsableFixWithoutAddingJitterToRouteDistance() throws {
        var route = RouteRecording(startedAt: 100)
        route.accept(fix(longitude: 0, time: 101), at: 101)
        route.accept(fix(longitude: 0.00001, time: 108), at: 108)

        let obstacle = try XCTUnwrap(route.markObstacle(at: 108))
        XCTAssertEqual(obstacle.coordinate, coordinate(longitude: 0.00001))
        XCTAssertEqual(obstacle.distanceMeters, 0)
        XCTAssertEqual(route.segments[0].coordinates, [coordinate(longitude: 0)])
    }

    func testPhotoAttachmentPreservesOtherObstaclesAndRejectsInvalidData() throws {
        var route = RouteRecording(startedAt: 100)
        route.accept(fix(longitude: 0, time: 101), at: 101)
        let first = try XCTUnwrap(route.markObstacle(at: 101))
        _ = try XCTUnwrap(route.markObstacle(at: 102))
        let photo = Data([1, 2, 3])

        XCTAssertFalse(route.attachPhoto(Data(), toObstacle: first.number))
        XCTAssertFalse(route.attachPhoto(photo, toObstacle: 3))
        XCTAssertTrue(route.attachPhoto(photo, toObstacle: first.number))
        XCTAssertEqual(route.obstacles[0].photo, photo)
        XCTAssertEqual(route.obstacles[0].coordinate, first.coordinate)
        XCTAssertNil(route.obstacles[1].photo)
    }

    /// Пересечения считаются один раз, а метки совпадают у текущего и сохранённого маршрутов.
    func testLiveCrossingsFireOnceAndMatchSavedMarkersAcrossSegments() throws {
        let input = CourseInput(name: "Обход", distance: "32", minutes: "5", seconds: "15", speed: "10")
        guard case .valid(let parameters) = input.validate() else {
            return XCTFail("Invalid test parameters")
        }
        var live = RouteRecording(startedAt: 100, parameters: parameters)
        var replay = RouteRecording(startedAt: 100)
        let fixes: [(longitude: Double, time: Double, expected: Int)] = [
            (0, 101, 0),
            (0.0002, 102, 2),
            (0.0002, 102, 0), // duplicate
            (0.00021, 103, 0), // jitter
            (0.004, 133, 0), // first fix after signal loss
            (0.0042, 134, 1),
            (0.0044, 135, 0), // beyond the planned distance
        ]

        for sample in fixes {
            let point = fix(longitude: sample.longitude, time: sample.time)
            XCTAssertEqual(live.accept(point, at: sample.time), sample.expected)
            replay.accept(point, at: sample.time)
            XCTAssertEqual(live.checkpointMapMarkers(), SavedCourse(parameters: parameters, route: replay).checkpointMapMarkers())
        }

        let saved = SavedCourse(parameters: parameters, route: live)
        let fromReplay = SavedCourse(parameters: parameters, route: replay, id: saved.id, finishedAt: saved.finishedAt)
        XCTAssertEqual(saved, fromReplay)
        XCTAssertEqual(saved.checkpointCount, 3)
        let markers = saved.checkpointMapMarkers()
        XCTAssertEqual(markers.map(\.firstMinute), [1, 2, 3])
        XCTAssertEqual(markers.map(\.lastMinute), [1, 2, 3])
        for marker in markers {
            XCTAssertEqual(marker.coordinate, try XCTUnwrap(saved.checkpoint(at: marker.firstMinute)).coordinate)
        }
        XCTAssertEqual(saved.checkpoint(at: 3)?.segmentID, 1)
    }

    func testLiveMapGroupsEarlierEdgesWhenCrossingTheDisplayLimit() {
        let input = CourseInput(name: "Трасса", distance: "3000", minutes: "300", seconds: "0", speed: "10")
        guard case .valid(let parameters) = input.validate() else {
            return XCTFail("Invalid test parameters")
        }
        var route = RouteRecording(startedAt: 0, parameters: parameters)
        func record(atMeters meters: Double, time: Double) {
            let longitude = meters / 111_195 // approximate meters per degree at the equator
            route.accept(fix(longitude: longitude, time: time), at: time)
        }
        record(atMeters: 0, time: 1)
        record(atMeters: 25, time: 2)
        record(atMeters: 2565, time: 3)
        let individual = route.checkpointMapMarkers()
        XCTAssertEqual(individual.map(\.firstMinute), Array(1...256))
        XCTAssertEqual(individual.map(\.lastMinute), Array(1...256))

        record(atMeters: 2575, time: 4)
        let grouped = route.checkpointMapMarkers()
        XCTAssertEqual(grouped.map(\.firstMinute), [1, 3, 257])
        XCTAssertEqual(grouped.map(\.lastMinute), [2, 256, 257])
        XCTAssertEqual(grouped, SavedCourse(parameters: parameters, route: route).checkpointMapMarkers())

        record(atMeters: 2595, time: 5)
        let extended = route.checkpointMapMarkers()
        XCTAssertEqual(Array(extended.dropLast()), grouped)
        XCTAssertEqual(extended.last?.firstMinute, 258)
        XCTAssertEqual(extended.last?.lastMinute, 259)
        XCTAssertEqual(extended, SavedCourse(parameters: parameters, route: route).checkpointMapMarkers())
    }

    private func coordinate(longitude: Double) -> RouteCoordinate {
        RouteCoordinate(latitude: 0, longitude: longitude)
    }

    private func fix(longitude: Double, time: Double, accuracy: Double = 3) -> RouteFix {
        RouteFix(coordinate: coordinate(longitude: longitude), accuracyMeters: accuracy, elapsedTime: time)
    }
}
