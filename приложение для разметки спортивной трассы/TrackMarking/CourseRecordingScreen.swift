import CoreLocation
import Foundation
import SwiftUI
import TrackMarkingCore
import UIKit

/// Экран пешего обхода. Показывает маршрут, принимает отметки препятствий
/// и управляет завершением сеанса и сохранением трассы.
struct CourseRecordingScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    // Один регистратор сохраняется на протяжении жизни экрана при обновлениях SwiftUI.
    @StateObject private var recorder: LiveRouteRecorder
    @State private var obstacleSheet: ObstacleSheet?
    // Снимок для сохранения и повторной попытки с тем же UUID.
    @State private var pendingCourse: SavedCourse?
    @State private var savePhase: SavePhase = .pending
    @State private var confirmsDiscard = false
    private let parameters: CourseParameters
    private let storage: CourseStorage
    private let onSaved: (SavedCourseSummary) -> Void
    private let onClose: () -> Void

    /// Состояния сохранения, определяющие доступные кнопки завершения и повтора.
    private enum SavePhase: Equatable {
        case pending, saving, failed, saved
    }

    init(
        parameters: CourseParameters, storage: CourseStorage,
        onSaved: @escaping (SavedCourseSummary) -> Void, onClose: @escaping () -> Void
    ) {
        self.parameters = parameters
        self.storage = storage
        self.onSaved = onSaved
        self.onClose = onClose
        _recorder = StateObject(wrappedValue: LiveRouteRecorder(parameters: parameters))
    }

    /// Выбирает список препятствий или карточку конкретного препятствия.
    private enum ObstacleSheet: Identifiable {
        case list
        case detail(RouteObstacle)

        var id: Int {
            switch self {
            case .list: return 0
            case .detail(let obstacle): return obstacle.number
            }
        }
    }

    var body: some View {
        let palette = CoursePalette(colorScheme)
        let hasRoute = recorder.route?.startCoordinate != nil

        RecordedRouteMap(route: recorder.route) { obstacle in
            obstacleSheet = .detail(obstacle)
        }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CoursePanel {
                    VStack(alignment: .leading, spacing: 12) {
                        TimelineView(.periodic(from: Date(), by: 1)) { _ in
                            // Таймер обновляет предупреждение о потере GPS, даже если координаты перестали приходить.
                            let status = recordingStatus(palette)
                            HStack(spacing: 9) {
                                Circle()
                                    .fill(status.color)
                                    .frame(width: 8, height: 8)
                                Image(systemName: status.symbol)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(status.color)
                                    .accessibilityHidden(true)
                                Text(status.text)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .accessibilityElement(children: .combine)
                        }

                        if let route = recorder.route, hasRoute {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Пройдено")
                                        .font(.caption)
                                        .foregroundStyle(palette.mutedInk)
                                    Text(formattedDistance(route.distanceMeters))
                                        .font(.title2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(palette.ink)
                                }
                                Spacer(minLength: 8)
                                Label("\(route.obstacles.count)", systemImage: "mappin.and.ellipse")
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(palette.action)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(palette.accentSurface, in: Capsule())
                                    .accessibilityLabel("Отмечено препятствий: \(route.obstacles.count)")
                            }
                        }

                        if recorder.phase == .denied || recorder.phase == .reducedAccuracy {
                            Button("Открыть настройки") {
                                if let settings = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(settings)
                                }
                            }
                            .buttonStyle(CourseActionStyle(kind: .secondary))
                        }

                        if recorder.phase == .recording {
                            TimelineView(.periodic(from: Date(), by: 1)) { _ in
                                // Повторная проверка блокирует кнопку при устаревании последней координаты.
                                let canMark = recorder.canMarkObstacle
                                VStack(alignment: .leading, spacing: 6) {
                                    Button {
                                        guard obstacleSheet == nil, let obstacle = recorder.markObstacle() else { return }
                                        obstacleSheet = .detail(obstacle)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Label("Отметить препятствие", systemImage: "mappin.and.ellipse")
                                            Spacer(minLength: 6)
                                            Text("\((recorder.route?.obstacles.count ?? 0).formatted())")
                                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                                .foregroundStyle(palette.action)
                                                .frame(minWidth: 30, minHeight: 30)
                                                .background(.white.opacity(0.92), in: Circle())
                                        }
                                    }
                                    .buttonStyle(CourseActionStyle(kind: .primary))
                                    .disabled(!canMark)
                                    .opacity(canMark ? 1 : 0.55)

                                    if !canMark {
                                        Text("Для отметки нужна свежая точка GPS.")
                                            .font(.footnote)
                                            .foregroundStyle(palette.mutedInk)
                                    }
                                }
                            }
                        }

                        finishControls(hasRoute: hasRoute)
                    }
                }
                .courseColumn()
                .padding(.vertical, 8)
                .background(palette.canvas.ignoresSafeArea(edges: .bottom))
            }
            .navigationTitle("Запись обхода")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(savePhase != .saved)
            .toolbar(.visible, for: .navigationBar)
            .toolbar {
                if let obstacles = recorder.route?.obstacles, !obstacles.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            obstacleSheet = .list
                        } label: {
                            Label("Препятствия", systemImage: "list.bullet")
                                .labelStyle(.iconOnly)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                    }
                }
            }
            .sheet(item: $obstacleSheet) { sheet in
                NavigationStack {
                    switch sheet {
                    case .detail(let obstacle):
                        obstacleDetail(obstacle)
                    case .list:
                        ObstacleListScreen(
                            obstacles: recorder.route?.obstacles ?? [],
                            detail: obstacleDetail,
                            onClose: { obstacleSheet = nil }
                        )
                    }
                }
            }
            .onAppear { recorder.start() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { recorder.refreshAuthorization() }
            }
            .confirmationDialog(
                "Выйти без сохранения обхода?", isPresented: $confirmsDiscard, titleVisibility: .visible
            ) {
                Button("Выйти без сохранения", role: .destructive) { dismiss() }
                Button("Отмена", role: .cancel) {}
            }
    }

    @ViewBuilder
    /// До первой записанной координаты сеанс можно отменить.
    /// При наличии маршрута завершение подготавливает запись для хранилища.
    private func finishControls(hasRoute: Bool) -> some View {
        CourseDivider()

        switch savePhase {
        case .pending:
            Button(hasRoute ? "Завершить запись" : "Отменить") {
                guard savePhase == .pending, recorder.phase != .finished else { return }
                recorder.finish()
                guard let route = recorder.route, route.startCoordinate != nil else {
                    dismiss()
                    return
                }
                pendingCourse = SavedCourse(parameters: parameters, route: route)
                saveCourse()
            }
            .buttonStyle(CourseActionStyle(kind: .secondary))
        case .saving:
            ProgressView("Сохраняем обход…")
        case .failed:
            Text("Не удалось сохранить обход. Данные ещё доступны на этом экране.")
                .font(.footnote)
                .foregroundStyle(CoursePalette(colorScheme).error)
            Button("Повторить сохранение", action: saveCourse)
                .buttonStyle(CourseActionStyle(kind: .primary))
            Button("Выйти без сохранения") { confirmsDiscard = true }
                .buttonStyle(CourseActionStyle(kind: .destructive))
        case .saved:
            Button("К моим трассам", action: onClose)
                .buttonStyle(CourseActionStyle(kind: .primary))
        }
    }

    /// Обновляет список трасс после успешной записи на диск.
    /// При ошибке сохраняет снимок в памяти для повторной попытки.
    private func saveCourse() {
        guard let course = pendingCourse, savePhase == .pending || savePhase == .failed else { return }
        savePhase = .saving
        Task { @MainActor in
            do {
                try await storage.save(course)
                onSaved(course.summary)
                savePhase = .saved
            } catch {
                savePhase = .failed
            }
        }
    }

    // Во время обхода фото попадает в состояние регистратора.
    // После успешного сохранения фото сначала записывается на диск.
    private func obstacleDetail(_ obstacle: RouteObstacle) -> ObstacleDetailsScreen {
        let canEdit = recorder.phase != .finished || savePhase == .saved
        guard canEdit else { return ObstacleDetailsScreen(obstacle: obstacle) }
        return ObstacleDetailsScreen(obstacle: obstacle) { photo in
            if recorder.phase == .finished {
                guard savePhase == .saved, let id = pendingCourse?.id else { return false }
                do {
                    try await storage.attachPhoto(photo, toObstacle: obstacle.number, inCourse: id)
                } catch {
                    return false
                }
            }
            return recorder.attachPhoto(photo, toObstacle: obstacle.number)
        }
    }

    // Текст, значок и цвет выводятся из одного состояния сеанса.
    private func recordingStatus(_ palette: CoursePalette) -> (text: LocalizedStringKey, symbol: String, color: Color) {
        switch recorder.phase {
        case .idle, .authorizing:
            return ("Разрешите геопозицию для записи обхода.", "location", palette.mutedInk)
        case .denied:
            return ("Разрешите приложению доступ к геопозиции в настройках.", "location.slash", palette.error)
        case .reducedAccuracy:
            return ("Включите точную геопозицию в настройках приложения.", "location.circle", palette.error)
        case .finished:
            let text: LocalizedStringKey = savePhase == .saved ? "Обход сохранён на устройстве" : "Запись завершена"
            return (text, "checkmark.circle.fill", palette.action)
        case .recording:
            if recorder.signalTimedOut {
                return ("Нет точного сигнала GPS", "location.slash", palette.error)
            }
            let text: LocalizedStringKey = recorder.route?.startCoordinate == nil ? "Ждём первую точку GPS" : "Идёт запись"
            return (text, "location.fill", palette.action)
        }
    }
}
