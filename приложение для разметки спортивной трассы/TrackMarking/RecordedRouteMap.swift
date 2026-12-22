import CoreLocation
import Foundation
import MapKit
import SwiftUI
import TrackMarkingCore
import UIKit

/// Общая карта записи и просмотра. Рисует сегменты по отдельности,
/// а препятствия и контрольные точки отображает как метки поверх маршрута.
struct RecordedRouteMap: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var camera: MapCameraPosition = .automatic
    private let segments: [RouteSegment]
    private let obstacles: [RouteObstacle]
    private let checkpoints: [CheckpointMapMarker]
    private let followsLatest: Bool
    private let onSelectObstacle: (RouteObstacle) -> Void

    private var startCoordinate: RouteCoordinate? { segments.first?.coordinates.first }
    private var latestCoordinate: RouteCoordinate? { segments.last?.coordinates.last }

    init(
        route: RouteRecording?,
        onSelectObstacle: @escaping (RouteObstacle) -> Void
    ) {
        self.init(
            segments: route?.segments ?? [], obstacles: route?.obstacles ?? [],
            checkpoints: route?.checkpointMapMarkers() ?? [],
            followsLatest: true, onSelectObstacle: onSelectObstacle
        )
    }

    init(
        segments: [RouteSegment], obstacles: [RouteObstacle], checkpoints: [CheckpointMapMarker] = [],
        followsLatest: Bool,
        onSelectObstacle: @escaping (RouteObstacle) -> Void
    ) {
        self.segments = segments
        self.obstacles = obstacles
        self.checkpoints = checkpoints
        self.followsLatest = followsLatest
        self.onSelectObstacle = onSelectObstacle
    }

    var body: some View {
        let palette = CoursePalette(colorScheme)

        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(segments) { segment in
                if segment.coordinates.count > 1 {
                    MapPolyline(coordinates: segment.coordinates.map(\.locationCoordinate))
                        .stroke(palette.action, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                } else if let point = segment.coordinates.first,
                          point != startCoordinate, point != latestCoordinate {
                    Annotation("Точка маршрута", coordinate: point.locationCoordinate) {
                        Circle().fill(palette.action).frame(width: 9, height: 9)
                    }
                }
            }
            if let start = startCoordinate {
                Marker("Старт", systemImage: "flag.fill", coordinate: start.locationCoordinate)
                    .tint(palette.action)
            }
            // При совпадении координат старта и конца карта показывает общую точку старта.
            if let latest = latestCoordinate, latest != startCoordinate {
                Annotation(followsLatest ? "Последняя точка" : "Финиш", coordinate: latest.locationCoordinate) {
                    Circle()
                        .fill(palette.action)
                        .overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                        .frame(width: 16, height: 16)
                }
            }
            ForEach(checkpoints) { checkpoint in
                let minutes = checkpoint.firstMinute == checkpoint.lastMinute
                    ? String(checkpoint.firstMinute) : "\(checkpoint.firstMinute)–\(checkpoint.lastMinute)"
                Annotation(
                    "Временная контрольная точка · \(minutes) мин",
                    coordinate: checkpoint.coordinate.locationCoordinate,
                    anchor: followsLatest ? .center : .top
                ) {
                    Label(minutes, systemImage: "clock.fill")
                        .font(.caption2.bold())
                        .monospacedDigit()
                        .foregroundStyle(palette.action)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(palette.surface, in: Capsule())
                        .overlay { Capsule().strokeBorder(palette.action) }
                        .accessibilityLabel("Временная контрольная точка · \(minutes) мин")
                }
                .annotationTitles(.hidden)
            }
            ForEach(obstacles) { obstacle in
                Annotation("Препятствие №\(obstacle.number)", coordinate: obstacle.coordinate.locationCoordinate, anchor: .bottom) {
                    Button {
                        onSelectObstacle(obstacle)
                    } label: {
                        Text(obstacle.number.formatted(.number.grouping(.never)))
                            .font(.subheadline.bold())
                            .monospacedDigit()
                            .foregroundStyle(palette.actionInk)
                            .padding(8)
                            .frame(minWidth: 34, minHeight: 34)
                            .background(palette.action, in: Capsule())
                            .overlay { Capsule().strokeBorder(palette.surface, lineWidth: 2) }
                            .frame(minWidth: 44, minHeight: 44, alignment: .bottom)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Препятствие №\(obstacle.number)")
                }
                .annotationTitles(.hidden)
            }
        }
        .overlay(alignment: .topTrailing) {
            if followsLatest, camera.positionedByUser, let latest = latestCoordinate {
                Button {
                    center(on: latest)
                } label: {
                    Image(systemName: "location.fill")
                        .font(.headline)
                        .foregroundStyle(palette.action)
                        .frame(width: 48, height: 48)
                        .background(palette.surface, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("К последней точке")
                .padding(12)
            }
        }
        .onChange(of: latestCoordinate, initial: true) { _, latest in
            // Ручное перемещение карты приостанавливает автоматическое центрирование.
            if followsLatest, let latest, !camera.positionedByUser { center(on: latest) }
        }
    }

    // Центрируем камеру, сохраняя текущий масштаб при его наличии.
    private func center(on coordinate: RouteCoordinate) {
        camera = .camera(MapCamera(
            centerCoordinate: coordinate.locationCoordinate,
            distance: camera.camera?.distance ?? 450
        ))
    }
}

private extension RouteCoordinate {
    var locationCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
