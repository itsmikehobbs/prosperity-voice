import AppKit
import CoreGraphics

/// Watches the keyboard with a CGEventTap and feeds the Fn gesture state machine.
/// Needs Accessibility permission (it can swallow the latch Space and Esc).
final class Hotkey {
    /// What a recording is for, chosen by the key held with Fn:
    /// Fn alone dictates, Fn + Control edits the selected text, Fn + Option writes a prompt.
    enum Intent: Equatable { case dictate, edit, prompt }

    var onAction: ((GestureAction) -> Void)?
    /// Called on the main thread when Control or Option is added after Fn went down.
    var onIntent: ((Intent) -> Void)?
    /// Set when Fn goes down, and upgraded if Control or Option joins while Fn is still held.
    var intent: Intent = .dictate

    static func intent(for flags: CGEventFlags) -> Intent {
        if flags.contains(.maskControl) { return .edit }
        if flags.contains(.maskAlternate) { return .prompt }
        return .dictate
    }
    private(set) var gesture = FnGesture()
    private var tap: CFMachPort?
    private var fnIsDown = false
    private var retryTimer: Timer?

    var isRunning: Bool { tap != nil }

    /// Start the tap, retrying every 2 seconds until Accessibility is granted.
    func start() {
        if install() { return }
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            if self?.install() == true { t.invalidate() }
        }
    }

    func resetGesture() { gesture.reset() }

    private func install() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<Hotkey>.fromOpaque(refcon).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .defaultTap, eventsOfInterest: mask,
                                          callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        Log.write("hotkey tap installed")
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let now = ProcessInfo.processInfo.systemUptime
        var gestureEvent: GestureEvent?

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        case .flagsChanged:
            let down = event.flags.contains(.maskSecondaryFn)
            if down != fnIsDown {
                // A new press picks the kind of recording. (Fn pressed to end hands-free doesn't.)
                if down && !gesture.isActive { intent = Self.intent(for: event.flags) }
                fnIsDown = down
                gestureEvent = down ? .fnDown(now) : .fnUp(now)
            } else if down, gesture.isActive, intent == .dictate {
                let added = Self.intent(for: event.flags)
                if added != .dictate {
                    intent = added
                    DispatchQueue.main.async { [weak self] in self?.onIntent?(added) }
                }
            }
        case .keyDown:
            // Ignore our own synthetic ⌘V and other posted events.
            if event.getIntegerValueField(.eventSourceUserData) == Inserter.syntheticMarker { break }
            switch event.getIntegerValueField(.keyboardEventKeycode) {
            case 49: gestureEvent = .spaceDown
            case 53: gestureEvent = .escape
            default: gestureEvent = .otherKeyDown(now)
            }
        case .keyUp:
            if event.getIntegerValueField(.keyboardEventKeycode) == 49 { gestureEvent = .spaceUp }
        default:
            break
        }

        guard let gestureEvent else { return Unmanaged.passUnretained(event) }
        let (action, swallow) = gesture.handle(gestureEvent)
        // Act after the key event is handed back. Starting the microphone can be slow, and while
        // this callback runs, every keystroke on the Mac waits (macOS switches the tap off if it's too slow).
        if action != .none {
            DispatchQueue.main.async { [weak self] in self?.onAction?(action) }
        }
        return swallow ? nil : Unmanaged.passUnretained(event)
    }
}
