import SwiftUI
import UIKit

struct MealCameraView: UIViewControllerRepresentable {
    let onResult: (Data?, Date) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.cameraCaptureMode = .photo
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onResult: onResult) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onResult: (Data?, Date) -> Void

        init(onResult: @escaping (Data?, Date) -> Void) { self.onResult = onResult }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onResult(nil, .now) }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let date = Date.now
            let data = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9)
            onResult(data, date)
        }
    }
}
