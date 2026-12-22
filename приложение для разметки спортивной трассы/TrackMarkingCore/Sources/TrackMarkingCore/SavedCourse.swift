import Foundation

/// Краткие сведения для списка. Полный маршрут и фотографии загружаются при открытии.
public struct SavedCourseSummary: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let name: String
    public let finishedAt: Date
    public let distanceMeters: Double
}

/// Достигнутая отметка с восстановленной координатой и номером сегмента.
public struct SavedCheckpoint: Equatable {
    public let minute: Int
    public let distanceMeters: Double
    public let coordinate: RouteCoordinate
    public let segmentID: Int
}

/// Метка карты для одной минуты либо диапазона минут одного GPS-отрезка.
/// При большом числе контрольных точек метки группируются по отрезкам.
public struct CheckpointMapMarker: Identifiable, Equatable {
    private static let individualMinuteLimit = 256

    public let firstMinute: Int
    public let lastMinute: Int
    public let coordinate: RouteCoordinate

    public var id: Int { firstMinute }

    static func makeMarkers(from spans: [CheckpointSpan], plan: MinuteCheckpointPlan) -> [Self] {
        var markers: [Self] = []
        appendMarkers(from: spans[...], plan: plan, to: &markers)
        return markers
    }

    /// Обновляет карту при записи. После перехода через порог группировки
    /// перестраивает прежние метки, при последующих обновлениях добавляет последний интервал.
    static func appendLatestSpan(from spans: [CheckpointSpan], plan: MinuteCheckpointPlan, to markers: inout [Self]) {
        guard let latest = spans.last else { return }
        // Crossing the display limit changes the representation of earlier edges too.
        if latest.firstMinute <= individualMinuteLimit + 1 && latest.lastMinute > individualMinuteLimit {
            markers = makeMarkers(from: spans, plan: plan)
        } else {
            appendMarkers(from: spans.suffix(1), plan: plan, to: &markers)
        }
    }

    private static func appendMarkers(from spans: ArraySlice<CheckpointSpan>, plan: MinuteCheckpointPlan, to markers: inout [Self]) {
        let groupByEdge = (spans.last?.lastMinute ?? 0) > individualMinuteLimit
        for span in spans {
            func append(first: Int, last: Int) {
                let middle = first + (last - first) / 2
                guard let point = plan.checkpoint(at: middle) else { return }
                markers.append(Self(firstMinute: first, lastMinute: last, coordinate: span.checkpoint(for: point).coordinate))
            }
            if groupByEdge {
                append(first: span.firstMinute, last: span.lastMinute)
            } else {
                for minute in span.firstMinute...span.lastMinute {
                    append(first: minute, last: minute)
                }
            }
        }
    }
}

/// Результат завершённого обхода для локального хранения и повторного просмотра.
/// Включает заданные параметры, записанный маршрут, препятствия и контрольные точки.
public struct SavedCourse: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let parameters: CourseParameters
    public let finishedAt: Date
    public let distanceMeters: Double
    public let segments: [RouteSegment]
    public private(set) var obstacles: [RouteObstacle]
    private let checkpointSpans: [CheckpointSpan]

    public var checkpointCount: Int { checkpointSpans.last?.lastMinute ?? 0 }

    public var summary: SavedCourseSummary {
        SavedCourseSummary(id: id, name: parameters.name, finishedAt: finishedAt, distanceMeters: distanceMeters)
    }

    public init(parameters: CourseParameters, route: RouteRecording, id: UUID = UUID(), finishedAt: Date = Date()) {
        self.id = id
        self.parameters = parameters
        self.finishedAt = finishedAt
        distanceMeters = route.distanceMeters
        segments = route.segments
        obstacles = route.obstacles
        // Готовые интервалы подходят, если маршрут записан по тем же параметрам.
        // Иначе восстанавливаем их повторным обходом сохранённых отрезков.
        if let progress = route.checkpointProgress, progress.plan.course == parameters {
            checkpointSpans = progress.spans
        } else {
            checkpointSpans = CheckpointProgress.replay(route.segments, parameters: parameters).spans
        }
    }

    /// Восстанавливает координату запрошенной минуты, если она была достигнута.
    public func checkpoint(at minute: Int) -> SavedCheckpoint? {
        guard let span = checkpointSpans.first(where: { $0.firstMinute <= minute && minute <= $0.lastMinute }),
              let point = MinuteCheckpointPlan(course: parameters).checkpoint(at: minute) else { return nil }
        return span.checkpoint(for: point)
    }

    public func checkpointMapMarkers() -> [CheckpointMapMarker] {
        CheckpointMapMarker.makeMarkers(from: checkpointSpans, plan: MinuteCheckpointPlan(course: parameters))
    }

    mutating func attachPhoto(_ photo: Data, toObstacle number: Int) -> Bool {
        obstacles.attachPhoto(photo, toObstacle: number)
    }

}

/// Накопленные интервалы контрольных точек с привязкой к GPS-отрезкам.
struct CheckpointProgress {
    let plan: MinuteCheckpointPlan
    private(set) var spans: [CheckpointSpan] = []

    init(_ parameters: CourseParameters) {
        plan = MinuteCheckpointPlan(course: parameters)
    }

    /// Регистрирует минуты, расстояния которых пересечены на новом отрезке.
    /// Разность last и previous задаёт число новых отметок для звуковой очереди.
    @discardableResult
    mutating func advance(
        from: RouteCoordinate, to: RouteCoordinate, segmentID: Int,
        fromDistance: Double, toDistance: Double
    ) -> Int {
        guard toDistance > fromDistance else { return 0 }
        let previous = spans.last?.lastMinute ?? 0
        let last = plan.lastReached(at: toDistance, after: previous)
        guard last > previous else { return 0 }
        spans.append(CheckpointSpan(
            firstMinute: previous + 1, lastMinute: last, segmentID: segmentID,
            from: from, to: to, fromDistance: fromDistance, toDistance: toDistance
        ))
        return last - previous
    }

    /// Воспроизводит расчёт по парам соседних координат внутри каждого сегмента.
    static func replay(_ segments: [RouteSegment], parameters: CourseParameters) -> Self {
        var progress = CheckpointProgress(parameters)
        var distance = 0.0
        for segment in segments {
            for (from, to) in zip(segment.coordinates, segment.coordinates.dropFirst()) {
                let endDistance = distance + from.distance(to: to)
                progress.advance(
                    from: from, to: to, segmentID: segment.id, fromDistance: distance, toDistance: endDistance
                )
                distance = endDistance
            }
        }
        return progress
    }
}

// Store crossings by edge so even tiny positive speeds do not require allocating one record per minute.
struct CheckpointSpan: Equatable, Codable, Sendable {
    let firstMinute: Int
    let lastMinute: Int
    let segmentID: Int
    let from: RouteCoordinate
    let to: RouteCoordinate
    let fromDistance: Double
    let toDistance: Double

    /// Находит долю пройденного отрезка для планового расстояния
    /// и интерполирует координату контрольной точки.
    func checkpoint(for point: MinuteCheckpoint) -> SavedCheckpoint {
        let fraction = min(1, max(0, (point.distanceMeters - fromDistance) / (toDistance - fromDistance)))
        return SavedCheckpoint(
            minute: point.minute, distanceMeters: point.distanceMeters,
            coordinate: coordinate(at: fraction), segmentID: segmentID
        )
    }

    private func coordinate(at fraction: Double) -> RouteCoordinate {
        if fraction == 0 { return from }
        if fraction == 1 { return to }
        let delta = to.longitude - from.longitude
        // У линии смены дат используем короткую разность долгот.
        let shortDelta = delta > 180 ? delta - 360 : (delta < -180 ? delta + 360 : delta)
        let longitude = from.longitude + shortDelta * fraction
        return RouteCoordinate(
            latitude: from.latitude + (to.latitude - from.latitude) * fraction,
            longitude: longitude > 180 ? longitude - 360 : (longitude < -180 ? longitude + 360 : longitude)
        )
    }
}
