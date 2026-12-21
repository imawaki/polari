import Foundation
import PolariCore
import UIKit
import Vision

struct VisionMeterReader {
    func readLCD(jpeg: Data, region: PolariCore.NormalizedRect) async -> DigitRead {
        guard let image = UIImage(data: jpeg), let cgImage = image.cgImage else {
            return .empty
        }
        let cropRect = CGRect(
            x: region.x * CGFloat(cgImage.width),
            y: region.y * CGFloat(cgImage.height),
            width: region.width * CGFloat(cgImage.width),
            height: region.height * CGFloat(cgImage.height)
        ).integral
        guard let cropped = cgImage.cropping(to: cropRect) else { return .empty }

        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let texts = observations.compactMap { $0.topCandidates(1).first }
                let joined = texts.map(\.string).joined(separator: " ")
                let value = DigitTextParser.allValues(in: joined)
                let confidence = texts.map { Double($0.confidence) }.max() ?? 0
                continuation.resume(returning: DigitRead(text: value, confidence: value.isEmpty ? 0 : confidence))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["en-US"]
            let handler = VNImageRequestHandler(cgImage: cropped, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: .empty)
            }
        }
    }
}
