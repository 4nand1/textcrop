import AppKit

/// What was copied, shown next to the pointer for a moment: the menu bar icon can be hidden behind the notch.
final class Note {
    private let label = NSTextField(wrappingLabelWithString: "")
    private var hide: DispatchWorkItem?
    private(set) lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        let back = NSVisualEffectView()
        back.material = .popover
        back.state = .active
        back.wantsLayer = true
        back.layer?.cornerRadius = 10
        back.layer?.masksToBounds = true
        label.isSelectable = false
        back.addSubview(label)
        panel.contentView = back
        return panel
    }()

    /// Sets the text and the size, without showing anything.
    func fill(_ text: String) {
        let line = text.replacingOccurrences(of: "\n", with: " ")
        label.stringValue = line.count > 64 ? line.prefix(64) + "…" : line
        let size = label.sizeThatFits(NSSize(width: 280, height: CGFloat.greatestFiniteMagnitude))
        panel.setContentSize(NSSize(width: ceil(size.width) + 24, height: ceil(size.height) + 16))
        label.frame = NSRect(x: 12, y: 8, width: ceil(size.width), height: ceil(size.height))
    }

    /// Below and right of the pointer, moved as needed to stay on that screen.
    static func origin(for size: NSSize, pointer: NSPoint, screen: NSRect) -> NSPoint {
        NSPoint(x: max(screen.minX + 8, min(pointer.x + 12, screen.maxX - size.width - 8)),
                y: max(screen.minY + 8, min(pointer.y - size.height - 12, screen.maxY - size.height - 8)))
    }

    func show(_ text: String, seconds: Double = 1.5) {
        fill(text)
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? .main else { return }
        panel.setFrameOrigin(Note.origin(for: panel.frame.size, pointer: pointer, screen: screen.visibleFrame))
        panel.orderFrontRegardless()
        hide?.cancel()
        let work = DispatchWorkItem { [panel] in panel.orderOut(nil) }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
