import Combine
import CoreLocation
import Foundation
import TrackMarkingCore

// The view creates this object on the main run loop, where Core Location also calls its delegate.
/// Связывает Core Location с RouteRecording. Публикует состояние для SwiftUI
/// и запускает звуковые сигналы после регистрации временных контрольных точек.
final class LiveRouteRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// Состояния сеанса, которые экран использует для подсказок и доступности действий.
    enum Phase: Equatable {
        case idle
        case authorizing
        case recording
        case denied
        case reducedAccuracy
        case finished
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var route: RouteRecording?
    private let manager = CLLocationManager()
    // Монотонные часы защищают интервалы сеанса от изменения системного времени.
    private let clockOrigin = ContinuousClock.now
    private let parameters: CourseParameters
    @MainActor private lazy var checkpointSignals = CheckpointSignalPlayer()

    var signalTimedOut: Bool {
        route?.signalTimedOut(at: elapsedTime) == true
    }

    /// Разрешает фиксацию только при активной записи и свежем измерении.
    var canMarkObstacle: Bool {
        phase == .recording && route?.canMarkObstacle(at: elapsedTime) == true
    }

    private var elapsedTime: TimeInterval {
        let elapsed = clockOrigin.duration(to: ContinuousClock.now).components
        return Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
    }

    init(parameters: CourseParameters) {
        self.parameters = parameters
        super.init()
        manager.activityType = .fitness
        // Walking a course needs the highest Core Location accuracy available, not the
        // lower-power general-purpose setting. Keep every location update so short bends
        // in the route are not skipped between fixes.
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.delegate = self
    }

    deinit {
        manager.stopUpdatingLocation()
    }

    /// Запускает начальную проверку разрешений при открытии экрана записи.
    func start() {
        guard phase == .idle else { return }
        updateAuthorization()
    }

    /// Останавливает Core Location, оставляя накопленный маршрут доступным экрану.
    func finish() {
        guard phase != .finished else { return }
        phase = .finished
        manager.stopUpdatingLocation()
    }

    func markObstacle() -> RouteObstacle? {
        guard phase == .recording else { return nil }
        let time = elapsedTime
        return route?.markObstacle(at: time)
    }

    func attachPhoto(_ photo: Data, toObstacle number: Int) -> Bool {
        route?.attachPhoto(photo, toObstacle: number) == true
    }

    /// Повторно проверяет разрешения после изменения настроек iOS.
    func refreshAuthorization() {
        guard phase != .idle, phase != .finished else { return }
        updateAuthorization()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshAuthorization()
    }

    /// Преобразует пакет измерений Core Location в данные ядра.
    /// Публикует маршрут и ставит звуки в очередь один раз после обработки пакета.
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard phase == .recording, var updated = route else { return }
        let wallTime = Date()
        let receivedAt = elapsedTime

        var reached = 0
        for location in locations {
            // Convert the fix's age to the session clock so segment gaps use monotonic time.
            let fix = RouteFix(
                coordinate: RouteCoordinate(
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude
                ),
                accuracyMeters: location.horizontalAccuracy,
                elapsedTime: receivedAt - wallTime.timeIntervalSince(location.timestamp)
            )
            reached += updated.accept(fix, at: receivedAt)
        }
        route = updated
        if reached > 0 {
            let count = reached
            Task { @MainActor [weak self] in self?.checkpointSignals.enqueue(count) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard phase == .recording else { return }
        if (error as? CLError)?.code == .denied {
            stopUpdates(with: .denied)
        }
        // A transient failure leaves location updates running. The signal timer reports the gap.
    }

    // С точной геопозицией запись может начаться или продолжиться.
    // При ограничении разрешения экран подсказывает, как включить необходимый доступ.
    private func updateAuthorization() {
        switch manager.authorizationStatus {
        case .notDetermined:
            guard phase != .authorizing else { return }
            stopUpdates(with: .authorizing)
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            guard manager.accuracyAuthorization == .fullAccuracy else {
                stopUpdates(with: .reducedAccuracy)
                return
            }
            guard phase != .recording else { return }
            // При восстановлении разрешения сохраняем ранее накопленные данные сеанса.
            if route == nil {
                route = RouteRecording(startedAt: elapsedTime, parameters: parameters)
            }
            phase = .recording
            manager.startUpdatingLocation()
        case .denied, .restricted:
            stopUpdates(with: .denied)
        @unknown default:
            stopUpdates(with: .denied)
        }
    }

    private func stopUpdates(with phase: Phase) {
        if self.phase == .recording {
            manager.stopUpdatingLocation()
        }
        self.phase = phase
    }
}
