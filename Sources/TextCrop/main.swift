import AppKit
import CoreImage

/// Black text on white, or light text on near-black, drawn offscreen.
func render(_ text: String, to url: URL, size: CGFloat = 30, height: Int = 90, dark: Bool = false) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: height, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    (dark ? NSColor(white: 0.12, alpha: 1) : .white).setFill()
    NSRect(x: 0, y: 0, width: 900, height: height).fill()
    (text as NSString).draw(at: NSPoint(x: 16, y: CGFloat(height) / 2 - size * 0.6), withAttributes: [
        .font: NSFont.systemFont(ofSize: size), .foregroundColor: dark ? NSColor(white: 0.88, alpha: 1) : NSColor.black,
    ])
    try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

func selftest() {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-selftest.png")
    defer { try? FileManager.default.removeItem(at: file) }
    var failed = false
    func expect(_ text: String, _ language: String, size: CGFloat = 30, height: Int = 90, dark: Bool = false) {
        render(text, to: file, size: size, height: height, dark: dark)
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
    let parsed = Engine.parseLanguages("List of available languages in \"/x/\" (3):\neng\nmon\nosd\n")
    print(parsed == ["eng", "mon"] ? "PASS language list" : "FAIL language list: \(parsed)")
    for (input, wanted) in [
        ("Энэ app Hb Mac дээр", "Энэ app нь Mac дээр"),
        ("Шинэ iPhone авах yy?", "Шинэ iPhone авах уу?"),
        ("Google Drive pyy хуул", "Google Drive руу хуул"),
        ("Slack-aap, Chrome-ooc, Mac-aac", "Slack-aap, Chrome-ooc, Mac-aac"),  // no Cyrillic: English stays
        ("Slack-aap явуул, Chrome-ooc ав", "Slack-аар явуул, Chrome-оос ав"),
        ("Огноо dd/mm/yy, файл song.aac", "Огноо dd/mm/yy, файл song.aac"),
    ] {
        let got = Engine.fixShortWords(input)
        print(got == wanted ? "PASS short words: \(got)" : "FAIL short words: \(got) != \(wanted)")
        if got != wanted { failed = true }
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
