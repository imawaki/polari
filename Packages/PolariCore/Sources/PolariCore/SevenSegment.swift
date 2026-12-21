import Foundation

/// Bits: a=1, b=2, c=4, d=8, e=16, f=32, g=64
public enum SevenSegmentMap {
    public static let digitMasks: [Character: UInt8] = [
        "0": 0b0111111,
        "1": 0b0000110,
        "2": 0b1011011,
        "3": 0b1001111,
        "4": 0b1100110,
        "5": 0b1101101,
        "6": 0b1111101,
        "7": 0b0000111,
        "8": 0b1111111,
        "9": 0b1101111,
        "-": 0b1000000
    ]

    public static let orderedDigits: [Character] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "-"]

    public static func character(for mask: UInt8) -> Character? {
        orderedDigits.first(where: { digitMasks[$0] == mask })
    }

    public static func nearestCharacter(for mask: UInt8) -> (Character, Double) {
        if let exact = character(for: mask) {
            return (exact, 1)
        }
        var best: Character = "?"
        var bestScore = -1
        for character in orderedDigits {
            guard let expected = digitMasks[character] else { continue }
            let distance = (mask ^ expected).nonzeroBitCount
            let score = 7 - distance
            if score > bestScore {
                best = character
                bestScore = score
            }
        }
        let confidence = max(0, Double(bestScore) / 7.0) * 0.7
        return (best, confidence)
    }
}

public enum SevenSegmentRenderer {
    public static func render(
        _ text: String,
        digitWidth: Int = 36,
        digitHeight: Int = 64,
        spacing: Int = 8,
        padding: Int = 12,
        ink: UInt8 = 20,
        background: UInt8 = 235,
        thickness: Int = 5
    ) -> GrayscaleImage {
        let characters = Array(text)
        let width = padding * 2 + max(1, characters.count) * digitWidth + max(0, characters.count - 1) * spacing
        let height = padding * 2 + digitHeight
        var image = GrayscaleImage(width: width, height: height, fill: background)
        var x = padding
        for character in characters {
            if character == "." {
                let cx = x + digitWidth / 4
                let cy = padding + digitHeight - thickness - 2
                fillRect(&image, x: cx, y: cy, w: thickness + 1, h: thickness + 1, value: ink)
                x += digitWidth / 2
            } else if let mask = SevenSegmentMap.digitMasks[character] {
                drawDigit(&image, mask: mask, originX: x, originY: padding, width: digitWidth, height: digitHeight, thickness: thickness, ink: ink)
                x += digitWidth + spacing
            } else {
                x += digitWidth + spacing
            }
        }
        return image
    }

    private static func drawDigit(
        _ image: inout GrayscaleImage,
        mask: UInt8,
        originX: Int,
        originY: Int,
        width: Int,
        height: Int,
        thickness: Int,
        ink: UInt8
    ) {
        let t = max(2, thickness)
        let inset = t
        if mask & 1 != 0 { fillRect(&image, x: originX + inset, y: originY, w: width - inset * 2, h: t, value: ink) }
        if mask & 2 != 0 { fillRect(&image, x: originX + width - t, y: originY + inset, w: t, h: height / 2 - inset, value: ink) }
        if mask & 4 != 0 { fillRect(&image, x: originX + width - t, y: originY + height / 2, w: t, h: height / 2 - inset, value: ink) }
        if mask & 8 != 0 { fillRect(&image, x: originX + inset, y: originY + height - t, w: width - inset * 2, h: t, value: ink) }
        if mask & 16 != 0 { fillRect(&image, x: originX, y: originY + height / 2, w: t, h: height / 2 - inset, value: ink) }
        if mask & 32 != 0 { fillRect(&image, x: originX, y: originY + inset, w: t, h: height / 2 - inset, value: ink) }
        if mask & 64 != 0 { fillRect(&image, x: originX + inset, y: originY + height / 2 - t / 2, w: width - inset * 2, h: t, value: ink) }
    }

    private static func fillRect(_ image: inout GrayscaleImage, x: Int, y: Int, w: Int, h: Int, value: UInt8) {
        for yy in y..<(y + h) {
            guard yy >= 0 && yy < image.height else { continue }
            for xx in x..<(x + w) {
                guard xx >= 0 && xx < image.width else { continue }
                image[xx, yy] = value
            }
        }
    }
}

public struct SevenSegmentReader: Sendable {
    public init() {}

    public func read(_ image: GrayscaleImage) -> DigitRead {
        guard image.width >= 8, image.height >= 8 else { return .empty }
        let binary = binarize(image)
        let boxes = splitGlyphs(binary)
        guard !boxes.isEmpty else { return .empty }

        var text = ""
        var confidences: [Double] = []
        let typicalHeight = boxes.map(\.height).max() ?? 1

        for box in boxes {
            if box.height < Int(Double(typicalHeight) * 0.45) && box.width < Int(Double(typicalHeight) * 0.45) {
                text.append(".")
                confidences.append(0.9)
                continue
            }
            let glyph = normalizedGlyph(binary, box: box, typicalHeight: typicalHeight)
            let (mask, decisiveness) = segmentMask(glyph)
            if mask == 0b0000110 || (box.width < Int(Double(box.height) * 0.38) && mask & 0b0111001 == 0) {
                text.append("1")
                confidences.append(0.92)
                continue
            }
            let (character, matchConfidence) = SevenSegmentMap.nearestCharacter(for: mask)
            if character == "?" { continue }
            text.append(character)
            let confidence = matchConfidence >= 0.99 ? max(0.85, decisiveness) : min(1, matchConfidence * 0.55 + decisiveness * 0.45)
            confidences.append(confidence)
        }

        let cleaned = DigitTextParser.primaryValue(in: text)
        guard !cleaned.isEmpty, !confidences.isEmpty else { return .empty }
        let confidence = confidences.reduce(0, +) / Double(confidences.count)
        return DigitRead(text: cleaned, confidence: confidence)
    }

    private func normalizedGlyph(_ binary: GrayscaleImage, box: PixelRect, typicalHeight: Int) -> GrayscaleImage {
        let cropped = binary.cropped(to: box)
        let targetHeight = max(24, typicalHeight)
        let targetWidth = max(14, Int(Double(targetHeight) * 0.58))
        if cropped.width >= Int(Double(cropped.height) * 0.38) {
            return cropped.resized(width: targetWidth, height: targetHeight)
        }
        var canvas = GrayscaleImage(width: targetWidth, height: targetHeight, fill: 0)
        let scaled = cropped.resized(width: max(3, targetWidth / 5), height: targetHeight)
        let originX = targetWidth - scaled.width - 1
        for y in 0..<targetHeight {
            for x in 0..<scaled.width {
                canvas[min(targetWidth - 1, originX + x), y] = scaled[x, y]
            }
        }
        return canvas
    }

    private func binarize(_ image: GrayscaleImage) -> GrayscaleImage {
        let mean = image.pixels.reduce(0) { $0 + Int($1) } / max(1, image.pixels.count)
        var darkCount = 0
        var lightCount = 0
        for pixel in image.pixels {
            if Int(pixel) < mean { darkCount += 1 } else { lightCount += 1 }
        }
        let inkIsDark = darkCount <= lightCount
        var out = image
        for i in 0..<out.pixels.count {
            let isInk = inkIsDark ? Int(out.pixels[i]) < mean : Int(out.pixels[i]) >= mean
            out.pixels[i] = isInk ? 1 : 0
        }
        return out
    }

    private func splitGlyphs(_ binary: GrayscaleImage) -> [PixelRect] {
        var columnInk = [Int](repeating: 0, count: binary.width)
        var rowInk = [Int](repeating: 0, count: binary.height)
        for y in 0..<binary.height {
            for x in 0..<binary.width where binary[x, y] == 1 {
                columnInk[x] += 1
                rowInk[y] += 1
            }
        }
        guard let top = rowInk.firstIndex(where: { $0 > 0 }),
              let bottom = rowInk.lastIndex(where: { $0 > 0 }) else {
            return []
        }
        let contentHeight = bottom - top + 1
        var boxes: [PixelRect] = []
        var x = 0
        while x < binary.width {
            if columnInk[x] == 0 {
                x += 1
                continue
            }
            let start = x
            while x < binary.width && columnInk[x] > 0 { x += 1 }
            let end = x - 1
            var localTop = binary.height
            var localBottom = 0
            for yy in top...bottom {
                for xx in start...end where binary[xx, yy] == 1 {
                    localTop = min(localTop, yy)
                    localBottom = max(localBottom, yy)
                }
            }
            if localBottom >= localTop {
                boxes.append(PixelRect(x: start, y: localTop, width: end - start + 1, height: localBottom - localTop + 1))
            }
        }
        return boxes.filter { $0.height >= max(3, contentHeight / 8) || $0.width >= 2 }
    }

    private func segmentMask(_ glyph: GrayscaleImage) -> (UInt8, Double) {
        let samples: [(UInt8, Double, Double, Double, Double)] = [
            (1, 0.20, 0.00, 0.80, 0.14),
            (2, 0.84, 0.12, 1.00, 0.46),
            (4, 0.84, 0.54, 1.00, 0.88),
            (8, 0.20, 0.86, 0.80, 1.00),
            (16, 0.00, 0.54, 0.16, 0.88),
            (32, 0.00, 0.12, 0.16, 0.46),
            (64, 0.20, 0.43, 0.80, 0.57)
        ]
        var ratios: [Double] = []
        for (_, x0, y0, x1, y1) in samples {
            ratios.append(inkRatio(glyph, x0: x0, y0: y0, x1: x1, y1: y1))
        }
        let threshold = 0.16
        var mask: UInt8 = 0
        var decisiveness = 0.0
        for (index, sample) in samples.enumerated() {
            let ratio = ratios[index]
            if ratio >= threshold {
                mask |= sample.0
            }
            decisiveness += min(1, abs(ratio - threshold) / max(0.2, threshold))
        }
        return (mask, min(1, decisiveness / 7.0))
    }

    private func inkRatio(_ glyph: GrayscaleImage, x0: Double, y0: Double, x1: Double, y1: Double) -> Double {
        let xa = max(0, min(glyph.width - 1, Int(x0 * Double(glyph.width))))
        let ya = max(0, min(glyph.height - 1, Int(y0 * Double(glyph.height))))
        let xb = max(xa + 1, min(glyph.width, Int(x1 * Double(glyph.width))))
        let yb = max(ya + 1, min(glyph.height, Int(y1 * Double(glyph.height))))
        var ink = 0
        var total = 0
        for y in ya..<yb {
            for x in xa..<xb {
                total += 1
                if glyph[x, y] == 1 { ink += 1 }
            }
        }
        return total == 0 ? 0 : Double(ink) / Double(total)
    }
}
