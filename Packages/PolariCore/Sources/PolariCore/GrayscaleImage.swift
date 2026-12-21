import Foundation

public struct PixelRect: Equatable, Sendable, Codable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct NormalizedRect: Equatable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var isValid: Bool {
        width > 0.01 && height > 0.01 && x >= 0 && y >= 0 && x + width <= 1.0001 && y + height <= 1.0001
    }

    public func pixelRect(imageWidth: Int, imageHeight: Int) -> PixelRect {
        let px = max(0, min(imageWidth - 1, Int((x * Double(imageWidth)).rounded(.down))))
        let py = max(0, min(imageHeight - 1, Int((y * Double(imageHeight)).rounded(.down))))
        let pw = max(1, min(imageWidth - px, Int((width * Double(imageWidth)).rounded(.up))))
        let ph = max(1, min(imageHeight - py, Int((height * Double(imageHeight)).rounded(.up))))
        return PixelRect(x: px, y: py, width: pw, height: ph)
    }
}

public struct GrayscaleImage: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(width > 0 && height > 0)
        precondition(pixels.count == width * height)
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public init(width: Int, height: Int, fill: UInt8) {
        self.init(width: width, height: height, pixels: Array(repeating: fill, count: width * height))
    }

    public subscript(x: Int, y: Int) -> UInt8 {
        get { pixels[y * width + x] }
        set { pixels[y * width + x] = newValue }
    }

    public func cropped(to rect: PixelRect) -> GrayscaleImage {
        let x0 = max(0, rect.x)
        let y0 = max(0, rect.y)
        let x1 = min(width, rect.x + rect.width)
        let y1 = min(height, rect.y + rect.height)
        let w = max(1, x1 - x0)
        let h = max(1, y1 - y0)
        var out = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                out[y * w + x] = self[x0 + x, y0 + y]
            }
        }
        return GrayscaleImage(width: w, height: h, pixels: out)
    }

    public func resized(width newWidth: Int, height newHeight: Int) -> GrayscaleImage {
        var out = [UInt8](repeating: 0, count: newWidth * newHeight)
        for y in 0..<newHeight {
            let sy = min(height - 1, y * height / newHeight)
            for x in 0..<newWidth {
                let sx = min(width - 1, x * width / newWidth)
                out[y * newWidth + x] = self[sx, sy]
            }
        }
        return GrayscaleImage(width: newWidth, height: newHeight, pixels: out)
    }

    public func meanAbsoluteDifference(from other: GrayscaleImage) -> Double {
        let a = resized(width: 32, height: 32)
        let b = other.resized(width: 32, height: 32)
        var total = 0
        for i in 0..<a.pixels.count {
            total += abs(Int(a.pixels[i]) - Int(b.pixels[i]))
        }
        return Double(total) / Double(a.pixels.count) / 255.0
    }
}
