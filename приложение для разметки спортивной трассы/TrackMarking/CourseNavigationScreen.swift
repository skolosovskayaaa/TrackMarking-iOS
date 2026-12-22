import Foundation
import SwiftUI
import TrackMarkingCore

/// Экраны стека навигации и данные, необходимые для каждого перехода.
enum CourseDestination: Hashable {
    case form
    case preparation(CourseParameters)
    case recording(CourseParameters)
    case saved(UUID)
}

/// Хранит состояние навигации, черновик формы и краткие сведения для списка.
struct CourseNavigationScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var path: [CourseDestination] = []
    // Черновик живёт в корневом экране и доступен при возврате из подготовки.
    @State private var draft = CourseInput()
    @State private var showsValidation = false
    @State private var savedCourses: [SavedCourseSummary] = []
    @State private var loadingCourses = true
    @State private var loadFailed = false
    // Хранилище находится в Application Support внутри контейнера приложения.
    @State private var storage = CourseStorage(directory: URL.applicationSupportDirectory
        .appendingPathComponent("TrackMarking", isDirectory: true)
        .appendingPathComponent("Walks", isDirectory: true))

    var body: some View {
        NavigationStack(path: $path) {
            CourseHomeScreen(
                courses: savedCourses,
                loading: loadingCourses,
                loadFailed: loadFailed,
                onRetry: { Task { await loadCourses() } },
                onCreate: {
                    draft = CourseInput()
                    showsValidation = false
                    path.append(.form)
                }
            )
            .navigationTitle("Мои трассы")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CourseDestination.self) { destination in
                switch destination {
                case .form:
                    CourseFormScreen(draft: $draft, showsValidation: $showsValidation) { course in
                        path.append(.preparation(course))
                    }
                case .preparation(let course):
                    CoursePreparationScreen(course: course) {
                        guard path.last == .preparation(course) else { return }
                        path.append(.recording(course))
                    }
                case .recording(let course):
                    CourseRecordingScreen(parameters: course, storage: storage) { summary in
                        // При обновлении заменяем запись с тем же UUID, чтобы не создавать дубликат.
                        savedCourses.removeAll { $0.id == summary.id }
                        savedCourses.insert(summary, at: 0)
                    } onClose: {
                        path.removeAll()
                    }
                case .saved(let id):
                    SavedCourseScreen(id: id, storage: storage)
                }
            }
        }
        .tint(CoursePalette(colorScheme).action)
        .task { await loadCourses() }
    }

    @MainActor
    private func loadCourses() async {
        loadingCourses = true
        defer { loadingCourses = false }
        do {
            savedCourses = try await storage.summaries()
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }
}

#Preview("Мои трассы") {
    CourseNavigationScreen()
        .preferredColorScheme(.light)
}
