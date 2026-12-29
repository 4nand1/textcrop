import AppKit
import Carbon.HIToolbox
import ServiceManagement

private func text(_ mn: String, _ en: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("mn") == true ? mn : en
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var hotKey: EventHotKeyRef?
    private var busy = false
    private var last = ""
    private let note = Note()
    /// Asking Tesseract means starting a process, so ask once per menu opening, not once per menu row.
    private var extra = Engine.tesseractLanguages()

    private var language: String {
        get {
            let saved = UserDefaults.standard.string(forKey: "language") ?? "auto"
            // Tesseract or its language may have been removed since.
            return saved.hasPrefix("tess:") && !extra.contains(String(saved.dropFirst(5))) ? "auto" : saved
        }
        set { UserDefaults.standard.set(newValue, forKey: "language") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setIcon("text.viewfinder")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        registerHotKey()
    }

    private func setIcon(_ symbol: String) {
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "TextCrop")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        extra = Engine.tesseractLanguages()
        menu.addItem(withTitle: text("Дэлгэцээс текст авах   ⇧⌘2", "Capture Text   ⇧⌘2"), action: #selector(capture), keyEquivalent: "").target = self
        if !last.isEmpty {
            let preview = last.replacingOccurrences(of: "\n", with: " ").prefix(40)
            menu.addItem(withTitle: text("Дахин хуулах", "Copy again") + ": \(preview)", action: #selector(copyLast), keyEquivalent: "").target = self
        }
        let languages = NSMenu()
        func add(_ title: String, _ code: String) {
            let entry = languages.addItem(withTitle: title, action: #selector(pick), keyEquivalent: "")
            entry.target = self
            entry.representedObject = code
            entry.state = code == language ? .on : .off
        }
        func name(_ code: String) -> String { Locale(identifier: text("mn", "en")).localizedString(forIdentifier: code) ?? code }
        add(text("Автомат", "Automatic"), "auto")
        languages.addItem(.separator())
        Engine.visionLanguages().forEach { add(name($0), $0) }
        languages.addItem(.separator())
        if extra.isEmpty {
            languages.addItem(withTitle: text("Бусад хэл (Tesseract суулгах)…", "More languages (install Tesseract)…"), action: #selector(help), keyEquivalent: "").target = self
        }
        extra.forEach { add("\(name($0)) (Tesseract)", "tess:\($0)") }
        let parent = menu.addItem(withTitle: text("Хэл", "Language"), action: nil, keyEquivalent: "")
        parent.submenu = languages
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: text("Mac асахад нээх", "Open at login"), action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: text("Гарах", "Quit TextCrop"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        try? service.status == .enabled ? service.unregister() : service.register()
    }

    @objc private func pick(_ sender: NSMenuItem) { language = sender.representedObject as? String ?? "auto" }

    @objc private func help() {
        NSWorkspace.shared.open(URL(string: "https://github.com/4nand1/textcrop#more-languages")!)
    }

    @objc private func copyLast() { copy(last) }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc func capture() {
        guard !busy else { return }
        guard CGPreflightScreenCaptureAccess() else { askForScreenAccess(); return }
        busy = true
        let language = language
        DispatchQueue.global(qos: .userInitiated).async {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("textcrop-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: file) }
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-i", "-x", file.path] // interactive crosshair, silent
            try? shot.run()
            shot.waitUntilExit()
            // No file means the user pressed Escape.
            guard FileManager.default.fileExists(atPath: file.path) else {
                DispatchQueue.main.async { self.busy = false }
                return
            }
            // A full page takes seconds; a small crop is done before this would show.
            let wait = DispatchWorkItem { self.note.show(text("Уншиж байна…", "Reading…"), seconds: 60) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: wait)
            let result = Result { try Engine.recognize(file, language: language) }
            DispatchQueue.main.async {
                wait.cancel()
                self.finish(result)
            }
        }
    }

    private func finish(_ result: Result<String, Error>) {
        busy = false
        var found = false
        if case .success(let text) = result, !text.isEmpty {
            last = text
            copy(text)
            found = true
        }
        note.show(found ? "✓ " + last : text("Текст олдсонгүй", "No text found"))
        setIcon(found ? "checkmark.circle.fill" : "xmark.circle")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.setIcon("text.viewfinder") }
    }

    /// Without this the shortcut would seem to do nothing after a denied permission.
    private func askForScreenAccess() {
        if CGRequestScreenCaptureAccess() { return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = text("TextCrop-д дэлгэц харах зөвшөөрөл хэрэгтэй", "TextCrop needs Screen Recording permission")
        alert.informativeText = text(
            "System Settings → Privacy & Security → Screen Recording хэсэгт TextCrop-ийг зөвшөөрөөд, аппыг дахин нээнэ үү. Аль хэдийн асаалттай бол (шинэчилсний дараа ингэдэг) «−» товчоор хасаад дахин нэмнэ үү.",
            "Allow TextCrop in System Settings → Privacy & Security → Screen Recording, then reopen it. If it is already on, as happens after an update, remove it with the − button and add it again.")
        alert.addButton(withTitle: text("Тохиргоо нээх", "Open Settings"))
        alert.addButton(withTitle: text("Болих", "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }

    /// Carbon hot keys work without the Accessibility permission.
    private func registerHotKey() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            (NSApp.delegate as? App)?.capture()
            return noErr
        }, 1, &event, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x54435250), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_2), UInt32(cmdKey | shiftKey), id, GetApplicationEventTarget(), 0, &hotKey)
    }
}
