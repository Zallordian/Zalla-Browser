import Foundation
import ImageIO
import Photos
import UniformTypeIdentifiers
import UIKit

enum ImageExportFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case jpeg = "JPEG"
    case heic = "HEIC"
    case webp = "WebP"

    var id: String { rawValue }

    var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        case .webp: return .webP
        }
    }

    /// The formats from `formats` whose type identifier is in `supportedIdentifiers`. PNG and JPEG always stay.
    static func filtered(_ formats: [ImageExportFormat], supportedIdentifiers: [String]) -> [ImageExportFormat] {
        formats.filter { format in
            format == .png || format == .jpeg || supportedIdentifiers.contains(format.utType.identifier)
        }
    }

    /// The formats this device can write. A format ImageIO cannot encode (WebP on some systems) is simply not listed.
    static var available: [ImageExportFormat] {
        let supported = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return filtered(allCases, supportedIdentifiers: supported)
    }

    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .webp: return "webp"
        }
    }
}

enum ImageExporter {
    /// Longest side we decode. Larger photos are scaled down during decode so a huge image never stalls the UI.
    static let maxPixelLength = 4096

    /// Runs the decode and encode off the main actor. Call this from the export sheet.
    static func convertOffMain(data: Data, to format: ImageExportFormat, jpegQuality: CGFloat = 0.92) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try convert(data: data, to: format, jpegQuality: jpegQuality)
        }.value
    }

    nonisolated static func convert(data: Data, to format: ImageExportFormat, jpegQuality: CGFloat = 0.92) throws -> Data {
        let cgImage = try decodedImage(from: data)
        let mutable = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutable, format.utType.identifier as CFString, 1, nil
        ) else {
            throw ExportError.unsupportedFormat
        }
        var props: [CFString: Any] = [:]
        if format == .jpeg {
            props[kCGImageDestinationLossyCompressionQuality] = jpegQuality
        }
        CGImageDestinationAddImage(destination, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ExportError.encodeFailed
        }
        return mutable as Data
    }

    static func writeTemporary(data: Data, format: ImageExportFormat, baseName: String = "zalla-image") async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            let converted = try convert(data: data, to: format)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(baseName).\(format.fileExtension)")
            try converted.write(to: url, options: .atomic)
            return url
        }.value
    }

    static func saveToPhotos(data: Data, format: ImageExportFormat) async throws {
        let converted = try await convertOffMain(data: data, to: format)
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw ExportError.photosDenied
        }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: converted, options: nil)
        }
    }

    enum ExportError: LocalizedError {
        case invalidImage
        case unsupportedFormat
        case encodeFailed
        case photosDenied

        var errorDescription: String? {
            switch self {
            case .invalidImage: return "That image could not be read."
            case .unsupportedFormat: return "That export format is not supported on this device."
            case .encodeFailed: return "Could not encode the image."
            case .photosDenied: return "Photos access is needed to save images."
            }
        }
    }

    /// Decodes with a thumbnail cap so the full bitmap of a very large photo is never built.
    nonisolated static func decodedImage(from data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw ExportError.invalidImage
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelLength,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ExportError.invalidImage
        }
        return image
    }

    nonisolated static func pixelSize(of data: Data) throws -> (width: Int, height: Int) {
        let image = try decodedImage(from: data)
        return (image.width, image.height)
    }
}
