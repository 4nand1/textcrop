import AppKit
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Vision covers ~30 languages with no setup. Anything else (Mongolian, Hindi, Georgian...) goes through
/// Tesseract when it is installed.
enum Engine {
    static let tesseract = ["/opt/homebrew/bin/tesseract", "/usr/local/bin/tesseract"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    /// "auto", a Vision code such as "ru-RU", or "tess:mon".
    static func recognize(_ image: URL, language: String) throws -> String {
        // A QR code or barcode in the crop wins: its contents are what the user wants.
        let codes = barcodes(image)
        if !codes.isEmpty { return codes.joined(separator: "\n") }
        guard language.hasPrefix("tess:") else { return try vision(image, language: language) }
        let big = enlarged(image)
        defer { if big != image { try? FileManager.default.removeItem(at: big) } }
        return try runTesseract([big.path, "-", "-l", withEnglish(String(language.dropFirst(5)))])
    }

    static func barcodes(_ image: URL) -> [String] {
        let request = VNDetectBarcodesRequest()
        try? VNImageRequestHandler(url: image).perform([request])
        return (request.results ?? []).compactMap { $0.payloadStringValue }
    }

    /// Tesseract reads small text badly; a crop under 300 pixels tall is tripled first.
    static func enlarged(_ image: URL) -> URL {
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil), picture.height < 300 else { return image }
        let width = picture.width * 3, height = picture.height * 3
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        context.interpolationQuality = .high
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-\(UUID().uuidString).png")
        guard let result = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return image }
        CGImageDestinationAddImage(destination, result, nil)
        return CGImageDestinationFinalize(destination) ? target : image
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
