import SwiftUI
import UIKit

/// Обёртка UIKit-камеры для SwiftUI, возвращающая снимок, отмену или ошибку.
struct ObstacleCameraScreen: UIViewControllerRepresentable {
    enum Result {
        case cancelled
        case photo(UIImage)
        case failed
    }

    let onResult: (Result) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onResult: onResult) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onResult: (Result) -> Void

        init(onResult: @escaping (Result) -> Void) {
            self.onResult = onResult
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onResult(.cancelled)
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onResult((info[.originalImage] as? UIImage).map(Result.photo) ?? .failed)
        }
    }
}
