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
        let codes = barcodes(image), contents = codes.compactMap(\.payloadStringValue)
        // A crop that is mostly a QR code or barcode is about what the code holds. On a poster it comes after the text.
        let share = codes.reduce(0) { $0 + $1.boundingBox.width * $1.boundingBox.height }
        if !contents.isEmpty, share > 0.25 { return contents.joined(separator: "\n") }
        if contents.isEmpty { return try words(image, language: language) }
        // The squares of a code would be read as letters, and the number under a barcode is what it holds.
        guard let rest = covered(image, codes.map(\.boundingBox)) else { return contents.joined(separator: "\n") }
        defer { try? FileManager.default.removeItem(at: rest) }
        let text = ((try? words(rest, language: language)) ?? "").components(separatedBy: "\n").filter { !contents.contains($0) }
        return (text + contents).joined(separator: "\n").trimmingCharacters(in: .newlines)
    }

    private static func words(_ image: URL, language: String) throws -> String {
        if language == "tess:mon" { return try mongolian(image, seen: (try? lines(image, language: "auto")) ?? []) }
        if language == "auto" {
            let lines = try lines(image, language: language), seen = joined(lines)
            // Vision has no Mongolian and writes ө as е, ү as у, so Cyrillic gets a second look.
            // It also sees a lone Mongolian word as Latin ("Xaax") or as nothing, and is not sure of it.
            let sure = looksLikeVerb(seen) ? 0 : lines.map(\.confidence).max() ?? 0
            guard hasMongolian, hasCyrillic(seen) || sure <= (isAllTwins(seen) ? 0.3 : 0.5) && !hasOtherLetters(seen),
                  let read = try? mongolian(image, seen: lines) else { return seen }
            let better = hasCyrillic(seen) ? isMongolian(read) || sure <= 0.3 && isOnlyCyrillic(read) : isOnlyCyrillic(read)
            return better ? read : seen
        }
        guard language.hasPrefix("tess:") else { return joined(try lines(image, language: language)) }
        return try tesseract(image, String(language.dropFirst(5)), prepared)
    }

    private static let hasMongolian = tesseractLanguages().contains("mon")

    static func hasCyrillic(_ text: String) -> Bool { text.range(of: "\\p{Cyrillic}", options: .regularExpression) != nil }

    /// ö, ß, 保 and so on: some other language that Vision does know. It writes Э as €.
    static func hasOtherLetters(_ text: String) -> Bool { text.unicodeScalars.contains { !$0.isASCII && $0 != "€" } }

    static func isOnlyCyrillic(_ text: String) -> Bool {
        text.range(of: "^[\\p{Cyrillic}\\d\\s.,:;!?()%₮-]*\\p{Cyrillic}{3}[\\p{Cyrillic}\\d\\s.,:;!?()%₮-]*$", options: .regularExpression) != nil
    }

    /// "CAPEX" or "Xaax": could be either alphabet.
    static func isAllTwins(_ text: String) -> Bool { text.range(of: "^[aceopxyABCEHKMOPTXY]+$", options: .regularExpression) != nil }

    /// "TATAX" or "Xacax": Татах and Хасах in letters that Latin has too. Only with а, or CAPEX and BOTOX would match.
    static func looksLikeVerb(_ text: String) -> Bool {
        text.range(of: "^(?=.{5})[cpxBCHKMPTX]*[aA][acpxABCHKMPTX]*[aA][xX]$", options: .regularExpression) != nil
    }

    /// ө, ү or a common word that Russian and its neighbours do not have.
    static func isMongolian(_ text: String) -> Bool {
        text.range(of: "[өү]|\\b(нь|байна|дээр|энэ|гэж|болон|шинэ)\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Tesseract knows ө and ү but garbles English words; Vision is the other way round. Take the best of both.
    static func mongolian(_ image: URL, seen: [Line]) throws -> String {
        let text = try tesseract(image, "mon") { blackOnWhite($0, seen.map(\.box)) ?? prepared($0) }
        // Nothing around a lone doubtful word says that it is English.
        if seen.count == 1, !seen[0].text.contains(" "), seen[0].confidence <= 0.5, isOnlyCyrillic(text) { return text }
        // Vision may put a space before an ending: "Zoom -ээр".
        let other = joined(byRow(seen)).replacingOccurrences(of: "(?<=[A-Za-z]) -(?=[а-яөү])", with: "-", options: .regularExpression)
        return fixShortWords(merge(text, latinFrom: other))
    }

    /// `text` with its words replaced by the English ones that stand at the same place in `other`.
    static func merge(_ text: String, latinFrom other: String) -> String {
        let lines = text.components(separatedBy: "\n").map { $0.split(separator: " ").map(String.init) }
        var words = lines.flatMap { $0 }
        let others = other.split(whereSeparator: \.isWhitespace).map(String.init)
        // Cheapest alignment of the two word lists. A pair costs up to 1, a word without a partner 0.6.
        // ponytail: compares every pair of words, limit it to nearby ones if whole pages get slow.
        let left = words.map(folded), right = others.map(folded)
        var cost = [(0...others.count).map { Double($0) * 0.6 }]
        for i in words.indices {
            var row = [Double(i + 1) * 0.6]
            for j in others.indices {
                row.append(min(cost[i][j] + difference(left[i], right[j]), cost[i][j + 1] + 0.6, row[j] + 0.6))
            }
            cost.append(row)
        }
        var i = words.count, j = others.count, partner = [Int: Int]()
        while i > 0, j > 0 {
            if cost[i][j] == cost[i - 1][j] + 0.6 { i -= 1; continue }
            if cost[i][j] == cost[i][j - 1] + 0.6 { j -= 1; continue }
            i -= 1; j -= 1
            partner[i] = j
        }
        for (i, j) in partner where isEnglish(others[j]) || isAmount(others[j]) {
            // One word that Tesseract cut in two: "25 000T", "You Tube". The other half goes.
            for half in [i - 1, i + 1] where words.indices.contains(half) && partner[half] == nil {
                let both = half < i ? left[half] + left[i] : left[i] + left[half]
                if difference(both, right[j]) < difference(left[i], right[j]) { words[half] = "" }
            }
            words[i] = others[j]
        }
        var rest = words[...]
        return lines.map { line in
            defer { rest = rest.dropFirst(line.count) }
            return rest.prefix(line.count).filter { !$0.isEmpty }.joined(separator: " ")
        }.joined(separator: "\n")
    }

    /// Three Latin letters or more, at least one of which has no Cyrillic twin.
    static func isEnglish(_ word: String) -> Bool {
        let latin = word.filter { $0.isASCII && $0.isLetter }
        return latin.count >= 3 && latin.contains { !"aceopxybABCEHKMOPTXY".contains($0) }
    }

    /// 25,000 with or without a currency sign.
    static func isAmount(_ word: String) -> Bool {
        word.range(of: "^\\d{1,3}(,\\d{3})+", options: .regularExpression) != nil
    }

    /// Lower case, with letters that look alike made equal.
    static func folded(_ word: String) -> [Unicode.Scalar] {
        let twins: [Unicode.Scalar: Unicode.Scalar] = [
            "a": "а", "c": "с", "e": "е", "o": "о", "p": "р", "x": "х", "y": "у", "h": "н", "k": "к", "m": "м",
            "t": "т", "b": "в", "ө": "е", "ү": "у",
        ]
        return word.lowercased().unicodeScalars.map { twins[$0] ?? $0 }
    }

    /// Share of letters to change (0...1).
    static func difference(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Double {
        var row = Array(0...b.count)
        for i in a.indices {
            var diagonal = row[0]
            row[0] = i + 1
            for j in b.indices {
                let next = min(row[j + 1] + 1, row[j] + 1, diagonal + (a[i] == b[j] ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = next
            }
        }
        return Double(row[b.count]) / Double(max(a.count, b.count, 1))
    }

    private static func tesseract(_ image: URL, _ code: String, _ clean: (URL) -> URL) throws -> String {
        let clean = clean(image)
        defer { if clean != image { try? FileManager.default.removeItem(at: clean) } }
        return try runTesseract([clean.path, "-", "-l", withEnglish(code)])
    }

    static func barcodes(_ image: URL) -> [VNBarcodeObservation] {
        let request = VNDetectBarcodesRequest()
        try? VNImageRequestHandler(url: image).perform([request])
        return request.results ?? []
    }

    /// Tesseract reads small text and light-on-dark text badly: a crop under 300 pixels tall is tripled,
    /// light text is made dark.
    static func prepared(_ image: URL) -> URL {
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return image }
        let dark = isLightOnDark(picture), scale = picture.height < 300 ? 3 : 1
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
        return save(context) ?? image
    }

    /// The picture with white boxes over the given places (in fractions, from the bottom left).
    private static func covered(_ image: URL, _ boxes: [CGRect]) -> URL? {
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.scaleBy(x: CGFloat(picture.width), y: CGFloat(picture.height))
        boxes.forEach { context.fill($0) }
        return save(context)
    }

    private static func save(_ context: CGContext) -> URL? {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-\(UUID().uuidString).png")
        guard let result = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, result, nil)
        return CGImageDestinationFinalize(destination) ? target : nil
    }

    /// Places that look like text but that Vision did not read, such as a short table heading.
    private static func missed(by boxes: [CGRect], in context: CGContext) -> [CGRect] {
        guard let picture = context.makeImage() else { return [] }
        let request = VNDetectTextRectanglesRequest()
        try? VNImageRequestHandler(cgImage: picture).perform([request])
        return (request.results ?? []).map(\.boundingBox).filter { found in
            !boxes.contains { $0.intersects(found) }
        }
    }

    /// Every line in black on a white page, at its own place, whatever colours it had: a menu, a button and
    /// a chat bubble in one crop would otherwise confuse Tesseract. Nil when there are no lines.
    static func blackOnWhite(_ image: URL, _ boxes: [CGRect]) -> URL? {
        guard !boxes.isEmpty, let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        // Tesseract likes lines about 60 pixels tall.
        let line = boxes.map(\.height).sorted()[boxes.count / 2] * CGFloat(picture.height)
        let scale = min(3, max(1, Int((60 / max(line, 1)).rounded())))
        let width = picture.width * scale, height = picture.height * scale
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data?.bindMemory(to: UInt8.self, capacity: width * height) else { return nil }
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        var page = [UInt8](repeating: 255, count: width * height)
        for area in (boxes + missed(by: boxes, in: context)).map({ box -> CGRect in
            let pad = box.height * CGFloat(height) * 0.12
            return CGRect(x: box.minX * CGFloat(width), y: (1 - box.maxY) * CGFloat(height),
                          width: box.width * CGFloat(width), height: box.height * CGFloat(height))
                .insetBy(dx: -pad, dy: -pad).integral.intersection(whole)
        }) where !area.isEmpty {
            let rows = Int(area.minY)..<Int(area.maxY), columns = Int(area.minX)..<Int(area.maxX)
            // The most common gray is the background; the text is at the end the average leans to.
            var counts = [Int](repeating: 0, count: 256), sum = 0
            for y in rows { for x in columns {
                let gray = Int(data[y * width + x])
                counts[gray] += 1
                sum += gray
            } }
            let background = counts.firstIndex(of: counts.max()!)!
            let isLight = sum > background * rows.count * columns.count
            let text = isLight ? counts.lastIndex { $0 > 0 }! : counts.firstIndex { $0 > 0 }!
            guard text != background else { continue }
            for y in rows { for x in columns {
                let level = 255 * (Int(data[y * width + x]) - text) / (background - text)
                page[y * width + x] = UInt8(max(0, min(255, level)))
            } }
        }
        page.withUnsafeBufferPointer { data.update(from: $0.baseAddress!, count: page.count) }
        return save(context)
    }

    /// Whether the text is lighter than what is behind it. The most common gray is the background,
    /// and the letters pull the average to their side. Works on coloured buttons too.
    static func isLightOnDark(_ picture: CGImage) -> Bool {
        let shrink = max(1, max(picture.width, picture.height) / 800)
        let width = max(1, picture.width / shrink), height = max(1, picture.height / shrink)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return false }
        var counts = [Int](repeating: 0, count: 32), sum = 0
        for gray in UnsafeRawBufferPointer(start: data, count: width * height) {
            counts[Int(gray) / 8] += 1
            sum += Int(gray)
        }
        let background = counts.firstIndex(of: counts.max()!)! * 8 + 4
        return sum / (width * height) > background
    }

    /// Short Mongolian words and endings that Tesseract reads as English letters, ъ read as ь, and the tugrik sign.
    /// Only on lines that also have Cyrillic; endings only after a hyphen, so "song.aac" stays.
    static func fixShortWords(_ text: String) -> String {
        let words = [("(?<![A-Za-z/.-])Hb", "нь"), ("(?<![A-Za-z/.-])yy", "уу"), ("(?<![A-Za-z/.-])pyy", "руу"),
                     ("(?<=-)aap", "аар"), ("(?<=-)ooc", "оос"), ("(?<=-)aac", "аас"),
                     ("(?<=[Оо]б|[Сс]уб)ь(?=ект)", "ъ"), ("(?<=уул|улз|яв)ья", "ъя"),
                     ("(?<=\\d,\\d{3})[TТFҒ₸₽]", "₮"),
                     // 25,0007: no amount has four digits at the end.
                     ("(?<=[1-9]\\d{0,2}(,\\d{3}){0,3},\\d00)7(?!\\d)", "₮"), ("(?<=\\d )cap", "сар")]
        return text.components(separatedBy: "\n").map { line in
            guard hasCyrillic(line) else { return line }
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

    /// A line of text that Vision found; the box is in fractions of the picture, from the bottom left.
    struct Line { let text: String, box: CGRect; var confidence: Float = 1 }

    static func joined(_ lines: [Line]) -> String { lines.map(\.text).joined(separator: "\n") }

    /// Left to right, then down. Vision reads a table column by column, Tesseract row by row.
    static func byRow(_ lines: [Line]) -> [Line] {
        var rows: [[Line]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first, first.box.midY - line.box.midY < first.box.height / 2 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.flatMap { $0.sorted { $0.box.minX < $1.box.minX } }
    }

    static func lines(_ image: URL, language: String) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if language == "auto" {
            request.automaticallyDetectsLanguage = true
        } else {
            request.recognitionLanguages = [language, "en-US"]
        }
        try VNImageRequestHandler(url: image).perform([request])
        return (request.results ?? []).compactMap { found in
            found.topCandidates(1).first.map { Line(text: $0.string, box: found.boundingBox, confidence: $0.confidence) }
        }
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
