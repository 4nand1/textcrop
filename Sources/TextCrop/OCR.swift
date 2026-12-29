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
        let clean = prepared(image)
        defer { if clean != image { try? FileManager.default.removeItem(at: clean) } }
        let text = try runTesseract([clean.path, "-", "-l", withEnglish(String(language.dropFirst(5)))])
        return language == "tess:mon" ? fixShortWords(text) : text
    }

    static func barcodes(_ image: URL) -> [String] {
        let request = VNDetectBarcodesRequest()
        try? VNImageRequestHandler(url: image).perform([request])
        return (request.results ?? []).compactMap { $0.payloadStringValue }
    }

    /// Tesseract reads small text and light-on-dark text badly: a crop under 300 pixels tall is tripled,
    /// a dark one is inverted.
    static func prepared(_ image: URL) -> URL {
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return image }
        let dark = isDark(picture), scale = picture.height < 300 ? 3 : 1
        guard dark || scale > 1 else { return image }
        let width = picture.width * scale, height = picture.height * scale
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        context.interpolationQuality = .high
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(picture, in: whole)
        if dark {
            context.setBlendMode(.difference)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(whole)
        }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-\(UUID().uuidString).png")
        guard let result = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return image }
        CGImageDestinationAddImage(destination, result, nil)
        return CGImageDestinationFinalize(destination) ? target : image
    }

    /// The average brightness, read by shrinking the picture to one gray pixel.
    static func isDark(_ picture: CGImage) -> Bool {
        guard let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
        context.interpolationQuality = .medium
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (context.data?.load(as: UInt8.self) ?? 255) < 128
    }

    /// Short Mongolian words and endings that Tesseract reads as English letters.
    /// Only on lines that also have Cyrillic; endings only after a hyphen, so "song.aac" stays.
    static func fixShortWords(_ text: String) -> String {
        let words = [("(?<![A-Za-z/.-])Hb", "нь"), ("(?<![A-Za-z/.-])yy", "уу"), ("(?<![A-Za-z/.-])pyy", "руу"),
                     ("(?<=-)aap", "аар"), ("(?<=-)ooc", "оос"), ("(?<=-)aac", "аас")]
        return text.components(separatedBy: "\n").map { line in
            guard line.range(of: "[а-яёөү]", options: .regularExpression) != nil else { return line }
            return words.reduce(line) {
                $0.replacingOccurrences(of: $1.0 + "(?![A-Za-z])", with: $1.1, options: .regularExpression)
            }
        }.joined(separator: "\n")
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
