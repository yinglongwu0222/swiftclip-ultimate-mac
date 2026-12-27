import Foundation
import Vision

public enum ImageOCREngine {
    private static let ocrQueue = DispatchQueue(label: "dev.yinglongwu.swiftclip.ocr", qos: .utility)

    /// Runs on-device Apple Silicon Neural Engine OCR (Simplified/Traditional Chinese + English)
    /// on a locally stored image file without touching the network.
    public static func recognizeText(
        at imageURL: URL,
        completion: @escaping @Sendable (String?) -> Void
    ) {
        ocrQueue.async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

            let handler = VNImageRequestHandler(url: imageURL, options: [:])
            do {
                try handler.perform([request])
                let observations = request.results ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                completion(joined.isEmpty ? nil : joined)
            } catch {
                completion(nil)
            }
        }
    }
}
