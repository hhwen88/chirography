import Foundation
import SwiftUI
import UIKit

/// 临摹照片来源：拍照或从相册选。用 UIImagePickerController 包装，
/// allowsEditing 打开后用户可先裁掉多余背景，再作为临摹底图。
struct PhotoSourcePicker: UIViewControllerRepresentable {
    enum Source: Identifiable {
        case camera
        case photoLibrary

        var id: Int {
            switch self {
            case .camera: return 0
            case .photoLibrary: return 1
            }
        }

        var available: Bool {
            switch self {
            case .camera:
                return UIImagePickerController.isSourceTypeAvailable(.camera)
            case .photoLibrary:
                return UIImagePickerController.isSourceTypeAvailable(.photoLibrary)
            }
        }
    }

    let source: Source
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = source == .camera ? .camera : .photoLibrary
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: PhotoSourcePicker

        init(_ parent: PhotoSourcePicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            // 优先取裁剪后的图，用户裁过就能直接当干净底图。
            let picked = info[.editedImage] as? UIImage ?? info[.originalImage] as? UIImage
            parent.image = picked
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
