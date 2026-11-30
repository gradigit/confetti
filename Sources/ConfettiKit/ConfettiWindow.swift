import AppKit
import QuartzCore

/// A transparent, click-through window for displaying confetti
final class ConfettiWindow: NSWindow {

    /// Creates a confetti window covering the specified screen
    /// - Parameters:
    ///   - screen: The screen to cover with confetti
    ///   - windowLevel: Window level for the overlay
    convenience init(screen: NSScreen, windowLevel: WindowLevel = .statusBar) {
        self.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        configureWindow(size: screen.frame.size, windowLevel: windowLevel)
    }

    /// A window covering only `rect` (global screen coordinates), e.g. around the cursor
    convenience init(rect: CGRect, windowLevel: WindowLevel = .statusBar) {
        self.init(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        configureWindow(size: rect.size, windowLevel: windowLevel)
    }

    private func configureWindow(size: CGSize, windowLevel: WindowLevel = .statusBar) {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = windowLevel.nsWindowLevel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let bounds = CGRect(origin: .zero, size: size)
        let contentView = NSView(frame: bounds)
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = .clear
        self.contentView = contentView
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}
