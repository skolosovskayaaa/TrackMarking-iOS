import AVFoundation
import Foundation
import ImageIO
import PhotosUI
import SwiftUI
import TrackMarkingCore
import UIKit

/// Карточка препятствия и фотография.
/// Переданное действие attachPhoto включает добавление снимка.
struct ObstacleDetailsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var photo: UIImage?
    @State private var selection: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var requestingCamera = false
    @State private var importingPhoto = false
    @State private var savingPhoto = false
    @State private var errorMessage: LocalizedStringKey?
    private let obstacle: RouteObstacle
    private let attachPhoto: (@MainActor (Data) async -> Bool)?

    // Блокируем параллельный запуск камеры, импорта и сохранения.
    private var photoActionInProgress: Bool { requestingCamera || importingPhoto || savingPhoto }

    init(obstacle: RouteObstacle, attachPhoto: (@MainActor (Data) async -> Bool)? = nil) {
        self.obstacle = obstacle
        self.attachPhoto = attachPhoto
    }

    var body: some View {
        let palette = CoursePalette(colorScheme)

        CourseScreenLayout {
            CoursePanel {
                LabeledContent("От старта", value: formattedDistance(obstacle.distanceMeters))
            }

            VStack(alignment: .leading, spacing: 10) {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel("Фото препятствия")
                } else {
                    CoursePanel {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.title2.weight(.medium))
                                .foregroundStyle(palette.action)
                                .frame(width: 44, height: 44)
                                .background(palette.accentSurface, in: RoundedRectangle(cornerRadius: 14))
                                .accessibilityHidden(true)
                            Text("Фото не прикреплено")
                                .font(CourseTypography.cardTitle)
                            if attachPhoto != nil {
                                Text("Добавьте снимок препятствия, чтобы он сохранился вместе с трассой.")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.mutedInk)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 142)
                    }
                }
                if attachPhoto != nil {
                    Group {
                        Button(action: requestCamera) {
                            Label("Сделать фото", systemImage: "camera")
                        }
                        .buttonStyle(CourseActionStyle(kind: .primary))

                        PhotosPicker(selection: $selection, matching: .images) {
                            Label("Выбрать из медиатеки", systemImage: "photo")
                        }
                        .buttonStyle(CourseActionStyle(kind: .secondary))
                    }
                    .disabled(photoActionInProgress)
                }

                if importingPhoto {
                    ProgressView("Загружаем фото…")
                }
                if savingPhoto {
                    ProgressView("Сохраняем фото…")
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(palette.error)
                }
            }
        }
        .navigationTitle("Препятствие №\(obstacle.number)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if photo == nil, let data = obstacle.photo {
                photo = UIImage(data: data)
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово") { dismiss() }
                    .disabled(importingPhoto || savingPhoto)
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            ObstacleCameraScreen { result in
                showsCamera = false
                switch result {
                case .cancelled: break
                case .photo(let image):
                    let data = ObstaclePhoto.encodeCapture(image)
                    Task { await storePhoto(data) }
                case .failed: showPhotoError()
                }
            }
            .ignoresSafeArea()
        }
        .task(id: selection) {
            if let selection { await importPhoto(selection) }
        }
        .interactiveDismissDisabled(importingPhoto || savingPhoto)
    }

    /// Запрашивает доступ к камере по нажатию «Сделать фото».
    private func requestCamera() {
        guard !photoActionInProgress, !showsCamera else { return }
        errorMessage = nil
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorMessage = "Камера недоступна. Можно выбрать фото из медиатеки."
            return
        }

        requestingCamera = true
        Task { @MainActor in
            let granted: Bool
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                granted = true
            case .notDetermined:
                granted = await AVCaptureDevice.requestAccess(for: .video)
            default:
                granted = false
            }
            requestingCamera = false
            if granted && UIImagePickerController.isSourceTypeAvailable(.camera) {
                showsCamera = true
            } else {
                errorMessage = "Проверьте доступ к камере в настройках или выберите фото из медиатеки."
            }
        }
    }

    @MainActor
    /// Загружает выбранный снимок и уменьшает его вне главного актора.
    /// Проверка отмены не даёт применить результат после смены выбранного фото.
    private func importPhoto(_ item: PhotosPickerItem) async {
        importingPhoto = true
        errorMessage = nil
        defer {
            if selection == item {
                importingPhoto = false
                selection = nil
            }
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                showPhotoError()
                return
            }
            try Task.checkCancellation()
            let jpeg = await Task.detached(priority: .userInitiated) { ObstaclePhoto.importImage(data) }.value
            try Task.checkCancellation()
            guard selection == item else { return }
            await storePhoto(jpeg)
        } catch is CancellationError {
            return
        } catch {
            showPhotoError()
        }
    }

    @MainActor
    /// Проверяет, что данные декодируются как изображение.
    /// Меняет фото на экране после успешного прикрепления к записи.
    private func storePhoto(_ data: Data?) async {
        guard let data, let image = UIImage(data: data), let attachPhoto else {
            showPhotoError()
            return
        }
        savingPhoto = true
        defer { savingPhoto = false }
        guard await attachPhoto(data) else {
            showPhotoError()
            return
        }
        photo = image
        errorMessage = nil
    }

    private func showPhotoError() {
        errorMessage = "Не удалось прикрепить фото. Отметка препятствия сохранена."
    }
}

/// Подготавливает JPEG для локального хранения с длинной стороной до 1600 пикселей.
private enum ObstaclePhoto {
    private static let maxSide = 1600

    @MainActor
    static func encodeCapture(_ image: UIImage) -> Data? {
        let longestSide = max(image.size.width, image.size.height)
        guard longestSide.isFinite, longestSide > 0 else { return nil }
        let scale = min(1, CGFloat(maxSide) / longestSide)
        let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func importImage(_ data: Data) -> Data? {
        // ImageIO создаёт уменьшенное изображение с учётом ориентации исходника.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.8)
    }
}
