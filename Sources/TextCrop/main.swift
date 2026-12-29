import AppKit
import CoreImage

/// Black text on white, light text on near-black, or white text on a colour, drawn offscreen.
func render(_ text: String, to url: URL, size: CGFloat = 30, height: Int = 90, dark: Bool = false, color: NSColor? = nil) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: height, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    (color ?? (dark ? NSColor(white: 0.12, alpha: 1) : .white)).setFill()
    NSRect(x: 0, y: 0, width: 900, height: height).fill()
    (text as NSString).draw(at: NSPoint(x: 16, y: CGFloat(height) / 2 - size * 0.6), withAttributes: [
        .font: NSFont.systemFont(ofSize: size), .foregroundColor: color != nil ? NSColor.white : dark ? NSColor(white: 0.88, alpha: 1) : NSColor.black,
    ])
    try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

/// A dark menu, plain text and a blue bubble in one picture.
func renderMixed(to url: URL) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 700, pixelsHigh: 360, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let rows: [(String, NSColor, NSColor)] = [("Өглөө Zoom-ээр орно", .systemBlue, .white),
                                              ("Бүртгүүлэх", .white, .black), ("Нүүр хуудас", .black, .white)]
    for (i, (text, back, front)) in rows.enumerated() {
        back.setFill()
        NSRect(x: 0, y: i * 120, width: 700, height: 120).fill()
        (text as NSString).draw(at: NSPoint(x: 24, y: i * 120 + 44), withAttributes: [
            .font: NSFont.systemFont(ofSize: 26), .foregroundColor: front,
        ])
    }
    try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

/// A line of text with a small QR code beside it.
func renderPoster(_ code: NSBitmapImageRep, to url: URL) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 700, pixelsHigh: 260, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 700, height: 260).fill()
    ("Scan for tickets" as NSString).draw(at: NSPoint(x: 24, y: 120), withAttributes: [
        .font: NSFont.systemFont(ofSize: 26), .foregroundColor: NSColor.black,
    ])
    code.draw(in: NSRect(x: 500, y: 50, width: 160, height: 160))
    try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

func selftest() {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-selftest.png")
    defer { try? FileManager.default.removeItem(at: file) }
    var failed = false
    func expect(_ text: String, _ language: String, size: CGFloat = 30, height: Int = 90, dark: Bool = false,
                color: NSColor? = nil) {
        render(text, to: file, size: size, height: height, dark: dark, color: color)
        let got = (try? Engine.recognize(file, language: language)) ?? "<error>"
        print(got == text ? "PASS \(language): \(got)" : "FAIL \(language): \(got) != \(text)")
        if got != text { failed = true }
    }
    expect("The quick brown fox, 1234567890", "auto")
    expect("Xin chào, Straße, façade", "auto")
    expect("Привет, как дела?", "ru-RU")
    expect("Привет, как дела? Сегодня хорошая погода.", "auto")
    expect("今日はとても良い天気ですね。", "auto")
    expect("今天天气很好，我们去公园吧。", "auto")
    expect("안녕하세요 반갑습니다", "ko-KR")
    if Engine.tesseractLanguages().contains("mon") {
        expect("Өнөөдөр Үүрээр Өвөр Монгол руу явна.", "tess:mon")
        expect("Өнөөдөр Үүрээр Өвөр Монгол руу явна.", "tess:mon", size: 12, height: 30)
        // Dark mode, at Retina size and in a crop too tall to be enlarged.
        expect("Үүнийг хэрхэн хийхийг надад зааж өгөөч.", "tess:mon", size: 26, height: 60, dark: true)
        expect("Үүнийг хэрхэн хийхийг надад зааж өгөөч.", "tess:mon", size: 26, height: 400, dark: true)
        expect("Энэ app нь Windows болон Mac дээр ажиллана.", "tess:mon", size: 26, height: 60)
        expect("Дүү маань Photoshop дээр зургаа засаж байна.", "auto", size: 26, height: 60)
        expect("Энэ файл дээр Excel байна.", "auto", size: 26, height: 60)
        expect("Үйлчлүүлэгчийн гомдлыг хүлээн авлаа.", "tess:mon", size: 26, height: 60, color: .systemBlue)
        // One word on a button: Vision reads it as Latin or not at all.
        for word in ["Үнэ", "Хаах", "Хасах", "Төгрөг", "НЭМЭХ", "ҮНЭГҮЙ ТАТАХ"] {
            expect(word, "auto", size: 26, height: 60)
            expect(word, "auto", size: 26, height: 60, color: .systemBlue)
        }
        expect("Үнэ нь 1,250,000₮ болсон", "auto", size: 26, height: 60)
        renderMixed(to: file)
        let mixed = (try? Engine.recognize(file, language: "auto")) ?? "<error>"
        let missing = ["Нүүр хуудас", "Бүртгүүлэх", "Өглөө Zoom-ээр орно"].filter { !mixed.contains($0) }
        print(missing.isEmpty ? "PASS dark, light and blue in one crop" : "FAIL one crop misses \(missing): \(mixed)")
        if !missing.isEmpty { failed = true }
    } else {
        print("SKIP tess:mon (Tesseract Mongolian data not installed)")
    }
    let code = "https://github.com/4nand1/textcrop"
    let qr = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(code.utf8)])!.outputImage!
        .transformed(by: CGAffineTransform(scaleX: 8, y: 8))
    let rep = NSBitmapImageRep(ciImage: qr)
    try! rep.representation(using: .png, properties: [:])!.write(to: file)
    let scanned = (try? Engine.recognize(file, language: "auto")) ?? "<error>"
    print(scanned == code ? "PASS qr code" : "FAIL qr code: \(scanned)")
    if scanned != code { failed = true }
    renderPoster(NSBitmapImageRep(ciImage: qr), to: file)
    let poster = (try? Engine.recognize(file, language: "auto")) ?? "<error>"
    print(poster == "Scan for tickets\n" + code ? "PASS poster with a qr code" : "FAIL poster with a qr code: \(poster)")
    if poster != "Scan for tickets\n" + code { failed = true }
    for word in ["COPY", "BYE", "TAXI", "CAPEX", "BOTOX", "Größe", "ВХОД", "Меню"] { expect(word, "auto", size: 26, height: 60) }
    let parsed = Engine.parseLanguages("List of available languages in \"/x/\" (3):\neng\nmon\nosd\n")
    print(parsed == ["eng", "mon"] ? "PASS language list" : "FAIL language list: \(parsed)")
    for (input, wanted) in [
        ("Энэ app Hb Mac дээр", "Энэ app нь Mac дээр"),
        ("Шинэ iPhone авах yy?", "Шинэ iPhone авах уу?"),
        ("Google Drive pyy хуул", "Google Drive руу хуул"),
        ("Slack-aap, Chrome-ooc, Mac-aac", "Slack-aap, Chrome-ooc, Mac-aac"),  // no Cyrillic: English stays
        ("Slack-aap явуул, Chrome-ooc ав", "Slack-аар явуул, Chrome-оос ав"),
        ("Огноо dd/mm/yy, файл song.aac", "Огноо dd/mm/yy, файл song.aac"),
        ("Багц 25,000F, 3 cap", "Багц 25,000₮, 3 сар"),
        ("Нийт 1,250,0007, пи 3,1417", "Нийт 1,250,000₮, пи 3,1417"),
        ("Обьектын зургийг явуулья, уулзья. Харья, обьём", "Объектын зургийг явуулъя, уулзъя. Харья, обьём"),
    ] {
        let got = Engine.fixShortWords(input)
        print(got == wanted ? "PASS short words: \(got)" : "FAIL short words: \(got) != \(wanted)")
        if got != wanted { failed = true }
    }
    for (text, other, wanted) in [
        ("Энэ нь Ехсе! файл уу?\n200т-ээр үү?", "Энэ нь Excel файл уу? Zoom-ээр уу?", "Энэ нь Excel файл уу?\nZoom-ээр үү?"),
        ("Энэ app үү.", "Энэ арр V.", "Энэ app үү."),
        ("Өглөө\n\nҮдээс", "", "Өглөө\n\nҮдээс"),
        ("", "Excel", ""),
        ("Үнэ нь 25 0007 болсон", "Унэ нь 25,000Т болсон", "Үнэ нь 25,000Т болсон"),
    ] {
        let got = Engine.merge(text, latinFrom: other)
        print(got == wanted ? "PASS merge: \(got.debugDescription)" : "FAIL merge: \(got.debugDescription) != \(wanted.debugDescription)")
        if got != wanted { failed = true }
    }
    let cells = [("a", 0, 0.8), ("c", 0, 0.5), ("b", 0.5, 0.79), ("d", 0.5, 0.51)].map {
        Engine.Line(text: $0.0, box: CGRect(x: $0.1, y: $0.2, width: 0.3, height: 0.1))
    }
    let order = Engine.byRow(cells).map(\.text).joined()
    print(order == "abcd" ? "PASS table order" : "FAIL table order: \(order)")
    if order != "abcd" { failed = true }
    let screen = NSRect(x: 0, y: 0, width: 1000, height: 600), size = NSSize(width: 300, height: 50)
    for pointer in [NSPoint(x: 500, y: 300), NSPoint(x: 999, y: 1), NSPoint(x: 0, y: 599)] {
        let inside = screen.contains(NSRect(origin: Note.origin(for: size, pointer: pointer, screen: screen), size: size))
        print(inside ? "PASS note stays on screen" : "FAIL note leaves the screen at \(pointer)")
        if !inside { failed = true }
    }
    exit(failed || parsed != ["eng", "mon"] ? 1 : 0)
}

let arguments = CommandLine.arguments
if arguments.contains("--selftest") {
    selftest()
} else {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
