import AppKit

/// Black text on white, drawn offscreen.
func render(_ text: String, to url: URL) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 90, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 900, height: 90).fill()
    (text as NSString).draw(at: NSPoint(x: 16, y: 26), withAttributes: [
        .font: NSFont.systemFont(ofSize: 30), .foregroundColor: NSColor.black,
    ])
    try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

func selftest() {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-selftest.png")
    defer { try? FileManager.default.removeItem(at: file) }
    var failed = false
    func expect(_ text: String, _ language: String) {
        render(text, to: file)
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
    } else {
        print("SKIP tess:mon (Tesseract Mongolian data not installed)")
    }
    let parsed = Engine.parseLanguages("List of available languages in \"/x/\" (3):\neng\nmon\nosd\n")
    print(parsed == ["eng", "mon"] ? "PASS language list" : "FAIL language list: \(parsed)")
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
