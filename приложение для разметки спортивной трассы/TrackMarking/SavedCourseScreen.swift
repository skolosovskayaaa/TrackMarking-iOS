import Foundation
import SwiftUI
import TrackMarkingCore

/// Режим просмотра ранее записанной трассы. Загружает запись по UUID,
/// строит карту и открывает карточки препятствий с фотографиями.
struct SavedCourseScreen: View {
    @State private var loaded: (course: SavedCourse, markers: [CheckpointMapMarker])?
    @State private var loadFailed = false
    @State private var selectedObstacle: RouteObstacle?
    private let id: UUID
    private let storage: CourseStorage

    init(id: UUID, storage: CourseStorage) {
        self.id = id
        self.storage = storage
    }

    var body: some View {
        CourseScreenLayout {
            CourseHeading(title: "Сохранённая трасса")
            if let loaded {
                let course = loaded.course
                CourseParametersPanel(course: course.parameters)
                RecordedRouteMap(
                    segments: course.segments, obstacles: course.obstacles,
                    checkpoints: loaded.markers, followsLatest: false
                ) {
                    selectedObstacle = $0
                }
                .frame(height: 280)
                .clipShape(RoundedRectangle(cornerRadius: 16))

                CoursePanel {
                    VStack(spacing: 13) {
                        CourseParameterRow(title: "Пройдено", value: formattedDistance(course.distanceMeters))
                        CourseDivider()
                        CourseParameterRow(title: "Сегменты GPS", value: course.segments.count.formatted())
                        CourseDivider()
                        CourseParameterRow(
                            title: "Точки GPS", value: course.segments.reduce(0) { $0 + $1.coordinates.count }.formatted()
                        )
                        CourseDivider()
                        CourseParameterRow(title: "Достигнуто контрольных точек", value: course.checkpointCount.formatted())
                    }
                }

                if !course.obstacles.isEmpty {
                    Text("Препятствия").font(.headline)
                    ForEach(course.obstacles) { obstacle in
                        Button("Препятствие №\(obstacle.number)") { selectedObstacle = obstacle }
                            .buttonStyle(CourseActionStyle(kind: .secondary))
                    }
                }
            } else if loadFailed {
                Text("Не удалось открыть сохранённый обход.")
                Button("Повторить") { Task { await load() } }
                    .buttonStyle(CourseActionStyle(kind: .secondary))
            } else {
                ProgressView("Открываем трассу…")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $selectedObstacle) { obstacle in
            NavigationStack { ObstacleDetailsScreen(obstacle: obstacle) }
        }
        .task { await load() }
    }

    @MainActor
    private func load() async {
        loadFailed = false
        do {
            let course = try await storage.load(id: id)
            // Готовим метки вместе с загрузкой, чтобы не рассчитывать их при каждом обновлении экрана.
            loaded = (course, course.checkpointMapMarkers())
        } catch {
            loadFailed = true
        }
    }
}
