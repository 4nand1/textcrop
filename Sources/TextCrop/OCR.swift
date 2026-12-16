import AppKit
import Vision

/// Vision covers ~30 languages with no setup. Anything else (Mongolian, Hindi, Georgian...) goes through
/// Tesseract when it is installed.
enum Engine {
    static let tesseract = ["/opt/homebrew/bin/tesseract", "/usr/local/bin/tesseract"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    /// "auto", a Vision code such as "ru-RU", or "tess:mon".
    static func recognize(_ image: URL, language: String) throws -> String {
        language.hasPrefix("tess:")
            ? try runTesseract([image.path, "-", "-l", withEnglish(String(language.dropFirst(5)))])
            : try vision(image, language: language)
    }

    static func withEnglish(_ code: String) -> String { code == "eng" ? code : code + "+eng" }

    static func visionLanguages() -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? []
    }

    /// Installed Tesseract language codes, without the orientation and number models.
    static func tesseractLanguages() -> [String] {
        guard let list = try? runTesseract(["--list-langs"]) else { return [] }
        return parseLanguages(list)
    }

    static func parseLanguages(_ output: String) -> [String] {
        output.split(separator: "\n").map(String.init)
            .filter { !$0.contains(" ") && !["osd", "snum", "equ"].contains($0) }
    }

    private static func vision(_ image: URL, language: String) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if language == "auto" {
            request.automaticallyDetectsLanguage = true
        } else {
            request.recognitionLanguages = [language, "en-US"]
        }
        try VNImageRequestHandler(url: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    private static func runTesseract(_ arguments: [String]) throws -> String {
        guard let tesseract else { throw CocoaError(.fileNoSuchFile) }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: tesseract)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
