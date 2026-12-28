import SwiftUI
import UIKit
import ImageIO

struct ChatPhotoAttachment: Identifiable {
    let id = UUID()
    let image: UIImage
    let capturedAt: Date?
    let source: String // "camera" or "library"

    var shortTimeLabel: String {
        guard let dt = capturedAt else { return source == "camera" ? "Just now" : "No date" }
        let cal = Calendar.current
        let tf = DateFormatter()
        if cal.isDateInToday(dt) {
            tf.dateFormat = "h:mm a"
        } else {
            tf.dateFormat = "M/d h:mm a"
        }
        return tf.string(from: dt)
    }

    var isoTimestamp: String? {
        guard let dt = capturedAt else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return df.string(from: dt)
    }
}

func extractEXIFCaptureDate(from data: Data) -> Date? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
          let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
        return nil
    }
    var raw: String?
    if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
        raw = (exif[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? (exif[kCGImagePropertyExifDateTimeDigitized] as? String)
    }
    if raw == nil, let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
        raw = tiff[kCGImagePropertyTIFFDateTime] as? String
    }
    guard let rawStr = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !rawStr.isEmpty else {
        return nil
    }
    let df = DateFormatter()
    df.locale = Locale(identifier: "en_US_POSIX")
    for fmt in ["yyyy:MM:dd HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"] {
        df.dateFormat = fmt
        if let parsed = df.date(from: String(rawStr.prefix(19))) {
            return parsed
        }
    }
    return nil
}

struct CameraPicker: UIViewControllerRepresentable {
    let sourceType: UIImagePickerController.SourceType
    let onImagePicked: (UIImage) -> Void
    var onCancel: (() -> Void)? = nil
    var onCaptured: ((ChatPhotoAttachment) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(sourceType) ? sourceType : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let img = info[.originalImage] as? UIImage {
                let src = parent.sourceType == .camera ? "camera" : "library"
                var captured: Date? = parent.sourceType == .camera ? Date() : nil
                if captured == nil, let url = info[.imageURL] as? URL, let rawData = try? Data(contentsOf: url) {
                    captured = extractEXIFCaptureDate(from: rawData)
                }
                if let onCaptured = parent.onCaptured {
                    onCaptured(ChatPhotoAttachment(image: img, capturedAt: captured, source: src))
                }
                parent.onImagePicked(img)
            } else {
                parent.onCancel?()
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel?()
            parent.dismiss()
        }
    }
}

/// Guided camera presentation with a clear framing cue and optional accepted-half badge.
struct GuidedCameraSheet: View {
    let title: String
    let guidance: String
    let acceptedBadge: String?
    let acceptedThumbnail: UIImage?
    let onImagePicked: (UIImage) -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            CameraPicker(
                sourceType: .camera,
                onImagePicked: onImagePicked,
                onCancel: onCancel
            )
            .ignoresSafeArea()

            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    if let thumb = acceptedThumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 38, height: 38)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(PaperTheme.sage, lineWidth: 1.5)
                            )
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(title)
                                .font(.caption.weight(.bold))
                                .foregroundColor(.white)
                            if let badge = acceptedBadge, !badge.isEmpty {
                                Text(badge)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(PaperTheme.sage)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(PaperTheme.sage.opacity(0.22))
                                    .clipShape(Capsule())
                            }
                        }
                        if !guidance.isEmpty {
                            Text(guidance)
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.92))
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial.opacity(0.92))
                .background(Color.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
            }
            .padding(.horizontal, 16)
            .padding(.top, 54)
            .allowsHitTesting(false)
        }
    }
}
