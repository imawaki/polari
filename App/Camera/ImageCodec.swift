import CoreImage
import Foundation
import PolariCore
import UIKit

enum ImageCodec {
    static func grayscale(from image: GrayscaleImage) -> GrayscaleImage { image }

    static func grayscale(from cgImage: CGImage) -> GrayscaleImage {
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        pixels.withUnsafeMutableBytes { buffer in
            if let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) {
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        return GrayscaleImage(width: width, height: height, pixels: pixels)
    }

    static func grayscale(from image: UIImage) -> GrayscaleImage? {
        guard let cgImage = image.cgImage else { return nil }
        return grayscale(from: cgImage)
    }

    static func uiImage(from image: GrayscaleImage) -> UIImage? {
        let data = Data(image.pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        guard let cgImage = CGImage(
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: image.width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func jpegData(from image: GrayscaleImage, quality: CGFloat = 0.8) -> Data? {
        uiImage(from: image)?.jpegData(compressionQuality: quality)
    }

    static func jpegData(from pixelBuffer: CVPixelBuffer) -> Data? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.8)
    }

    static func grayscale(from pixelBuffer: CVPixelBuffer) -> GrayscaleImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return grayscale(from: cgImage)
    }
}
