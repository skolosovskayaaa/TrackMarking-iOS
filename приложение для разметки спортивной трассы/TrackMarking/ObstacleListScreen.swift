import SwiftUI
import TrackMarkingCore

/// Список препятствий, отмеченных при записи текущей трассы.
struct ObstacleListScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    let obstacles: [RouteObstacle]
    let detail: (RouteObstacle) -> ObstacleDetailsScreen
    let onClose: () -> Void

    var body: some View {
        CourseScreenLayout {
            ForEach(obstacles) { obstacle in
                NavigationLink {
                    detail(obstacle)
                } label: {
                    CoursePanel {
                        HStack {
                            Label("Препятствие №\(obstacle.number)", systemImage: "mappin.and.ellipse")
                            Spacer()
                            Text(formattedDistance(obstacle.distanceMeters))
                                .foregroundStyle(CoursePalette(colorScheme).mutedInk)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Препятствия")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово", action: onClose)
            }
        }
    }
}
