import Foundation

/// Широта и долгота одной точки маршрута в градусах.
public struct RouteCoordinate: Equatable, Codable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude //инициализатор, но тут еще не проверяется допустимость координат
    }

    /// Проверяет допустимые диапазоны широты и долготы.
    fileprivate var isValid: Bool { //свуойтсво доступно к обращению из других типоа
        (-90.0...90.0).contains(latitude) && (-180.0...180.0).contains(longitude)
    }

    /// Возвращает расстояние по дуге между двумя координатами в метрах.
    /// Формула гаверсинусов использует сферическую модель Земли.
    func distance(to other: Self) -> Double {
        let fromLatitude = latitude * .pi / 180
        let toLatitude = other.latitude * .pi / 180
        let latitudeTerm = sin((toLatitude - fromLatitude) / 2)
        let longitudeTerm = sin((other.longitude - longitude) * .pi / 360)
        let haversine = latitudeTerm * latitudeTerm
            + cos(fromLatitude) * cos(toLatitude) * longitudeTerm * longitudeTerm
        // Ограничиваем значение перед корнем и asin с учётом погрешности Double.
        return 2 * 6_371_008.8 * asin(sqrt(min(1, max(0, haversine))))
    }
}

/// Измерение Core Location, подготовленное для обработки в ядре.
/// Содержит координату, горизонтальную погрешность в метрах и время замера
/// в секундах по монотонным часам сеанса.
public struct RouteFix {
    public let coordinate: RouteCoordinate
    public let accuracyMeters: Double
    public let elapsedTime: TimeInterval

    public init(coordinate: RouteCoordinate, accuracyMeters: Double, elapsedTime: TimeInterval) {
        self.coordinate = coordinate
        self.accuracyMeters = accuracyMeters
        self.elapsedTime = elapsedTime
    }
}

/// Последовательность координат одного участка без длительного разрыва
/// между пригодными GPS-измерениями.
public struct RouteSegment: Identifiable, Equatable, Codable, Sendable {
    public let id: Int
    public fileprivate(set) var coordinates: [RouteCoordinate]
}

/// Отмеченное препятствие. Номер, координата и пройденное расстояние
/// фиксируются при добавлении, фотографию можно прикрепить позднее.
public struct RouteObstacle: Identifiable, Equatable, Codable, Sendable {
    public let number: Int
    public let coordinate: RouteCoordinate
    public let distanceMeters: Double
    public internal(set) var photo: Data?

    public var id: Int { number }
}

// Одно правило прикрепления фотографии для текущей и сохранённой трассы.
extension Array where Element == RouteObstacle {
    mutating func attachPhoto(_ photo: Data, toObstacle number: Int) -> Bool {
        guard !photo.isEmpty, number > 0 else { return false }
        // Номер препятствия начинается с 1, индекс массива — с 0.
        let expectedIndex = number - 1
        let index: Int
        if indices.contains(expectedIndex), self[expectedIndex].number == number {
            index = expectedIndex
        } else if let matchingIndex = firstIndex(where: { $0.number == number }) {
            // A decoded course can store its obstacles in a different order.
            index = matchingIndex
        } else {
            return false
        }
        self[index].photo = photo
        return true
    }
}

/// Состояние одного пешего обхода. Принимает измерения, строит сегменты,
/// накапливает фактически пройденное расстояние и регистрирует контрольные точки.
public struct RouteRecording {
    /// Максимальный возраст измерения в секундах при записи и фиксации препятствия.
    private static let maxFixAge: TimeInterval = 5
    public private(set) var segments: [RouteSegment] = []
    public private(set) var obstacles: [RouteObstacle] = []
    public private(set) var distanceMeters = 0.0
    private(set) var checkpointProgress: CheckpointProgress?
    // Готовые метки обновляются при пересечении очередной отметки расстояния.
    private var checkpointMarkers: [CheckpointMapMarker] = []
    private let startedAt: TimeInterval
    // Свежая координата пригодна для препятствия, даже если пользователь
    // переместился слишком мало для добавления точки в линию маршрута.
    private var lastUsableFix: RouteFix?
    // Следующий отрезок измеряем от точки, уже вошедшей в маршрут.
    private var lastRecordedFix: RouteFix?

    public var startCoordinate: RouteCoordinate? { segments.first?.coordinates.first }
    public var latestCoordinate: RouteCoordinate? { lastRecordedFix?.coordinate }
    private var lastUsableFixTime: TimeInterval { lastUsableFix?.elapsedTime ?? startedAt }

    /// При наличии проверенных параметров создаёт план контрольных точек для сеанса.
    public init(startedAt: TimeInterval, parameters: CourseParameters? = nil) {
        self.startedAt = startedAt
        checkpointProgress = parameters.map(CheckpointProgress.init)
    }

    public func checkpointMapMarkers() -> [CheckpointMapMarker] {
        checkpointMarkers
    }

    /// Сообщает о 15 секундах без пригодного GPS-измерения.
    public func signalTimedOut(at time: TimeInterval) -> Bool {
        time - lastUsableFixTime >= 15
    }

    /// Обрабатывает одно измерение и возвращает число новых достигнутых отметок.
    /// Нулевой результат возможен и при добавлении отрезка, если на нём нет отметок.
    @discardableResult
    public mutating func accept(_ fix: RouteFix, at time: TimeInterval) -> Int {
        // Отбрасываем старые и повторные измерения, точки из будущего,
        // измерения с погрешностью больше 20 м и недопустимые координаты.
        guard fix.elapsedTime > lastUsableFixTime,
              (0...Self.maxFixAge).contains(time - fix.elapsedTime),
              (0.0...20.0).contains(fix.accuracyMeters),
              fix.coordinate.isValid else { return 0 }

        // Считаем разрыв до обновления lastUsableFix, пока в ней предыдущее измерение.
        // При разрыве от 30 секунд начинаем новый сегмент.
        let startsSegment = fix.elapsedTime - lastUsableFixTime >= 30
        lastUsableFix = fix

        var reached = 0
        if let previous = lastRecordedFix, !startsSegment {
            let distance = previous.coordinate.distance(to: fix.coordinate)
            // Подавляем дрожание GPS. Порог равен 4 м либо половине большей погрешности.
            let movementThreshold = max(4, max(previous.accuracyMeters, fix.accuracyMeters) / 2)
            guard distance >= movementThreshold else { return 0 }

            // Сохраняем обе границы по расстоянию для вычисления положения отметок.
            let fromDistance = distanceMeters
            distanceMeters += distance
            let index = segments.count - 1
            let segmentID = segments[index].id
            segments[index].coordinates.append(fix.coordinate)
            reached = checkpointProgress?.advance(
                from: previous.coordinate, to: fix.coordinate, segmentID: segmentID,
                fromDistance: fromDistance, toDistance: distanceMeters
            ) ?? 0
            if reached > 0, let progress = checkpointProgress {
                CheckpointMapMarker.appendLatestSpan(from: progress.spans, plan: progress.plan, to: &checkpointMarkers)
            }
        } else {
            // Первая координата сегмента задаёт начало. Длину добавит следующий отрезок.
            segments.append(RouteSegment(id: segments.count, coordinates: [fix.coordinate]))
        }
        lastRecordedFix = fix
        return reached
    }

    /// Проверяет, что после последнего пригодного измерения прошло не более 5 секунд.
    public func canMarkObstacle(at time: TimeInterval) -> Bool {
        lastUsableFix != nil && (0...Self.maxFixAge).contains(time - lastUsableFixTime)
    }

    /// Фиксирует препятствие по свежей координате и текущему расстоянию от старта.
    public mutating func markObstacle(at time: TimeInterval) -> RouteObstacle? {
        guard canMarkObstacle(at: time), let fix = lastUsableFix else { return nil }
        let obstacle = RouteObstacle(
            number: obstacles.count + 1,
            coordinate: fix.coordinate,
            distanceMeters: distanceMeters,
            photo: nil
        )
        obstacles.append(obstacle)
        return obstacle
    }

    /// Записывает данные фотографии в препятствие с указанным порядковым номером.
    public mutating func attachPhoto(_ photo: Data, toObstacle number: Int) -> Bool {
        obstacles.attachPhoto(photo, toObstacle: number)
    }
}
