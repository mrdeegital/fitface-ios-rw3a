import Foundation
import Photos
import UIKit

public enum PhotoExportError: Error, LocalizedError {
    case permissionDenied
    case invalidImageData
    case saveFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Izin menambah foto ke iPhone Photos ditolak. Aktifkan di Settings → FitFace iOS → Photos."
        case .invalidImageData:
            return "File gambar tidak valid untuk diekspor ke Photos."
        case let .saveFailed(reason):
            return "Gagal menyimpan ke Photos: \(reason)"
        }
    }
}

/// Official, zero-risk exporter that saves 240×280 TVA Photo-Dial PNGs to iPhone Photos
/// (using add-only permission) for 1-tap installation via official Mi Fitness on iPhone 12.
public enum PhotoLibraryExporter {
    public static func savePNGToPhotos(_ pngData: Data) async throws {
        guard UIImage(data: pngData) != nil else {
            throw PhotoExportError.invalidImageData
        }

        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw PhotoExportError.permissionDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: pngData, options: nil)
            }) { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: PhotoExportError.saveFailed(error?.localizedDescription ?? "Unknown error"))
                }
            }
        }
    }
}
