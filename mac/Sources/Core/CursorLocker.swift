import AppKit
import CoreGraphics

/// On-demand cursor lock & hide during active edge slides.
/// Installs/enables the CGEventTap only while locked to keep idle CPU overhead at zero.
public final class CursorLocker {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var anchorPoint: CGPoint = .zero
    private var isLocked = false
    private let lockQueue = NSLock()

    public init() {}

    deinit {
        tearDown()
    }

    public func lock(hideCursor: Bool = true) {
        lockQueue.lock()
        defer { lockQueue.unlock() }
        guard !isLocked else { return }

        if let event = CGEvent(source: nil) {
            anchorPoint = event.location
        }
        isLocked = true

        ensureTapExists()
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: true)
        }
        if hideCursor {
            CGDisplayHideCursor(CGMainDisplayID())
        }
    }

    public func unlock() {
        lockQueue.lock()
        defer { lockQueue.unlock() }
        guard isLocked else { return }
        isLocked = false

        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        CGDisplayShowCursor(CGMainDisplayID())
        CGWarpMouseCursorPosition(anchorPoint)
    }

    private func ensureTapExists() {
        guard eventTap == nil else { return }
        let mask: CGEventMask = (1 << CGEventType.mouseMoved.rawValue) | (1 << CGEventType.leftMouseDragged.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let locker = Unmanaged<CursorLocker>.fromOpaque(refcon).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if locker.isLocked, let tap = locker.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }
                if locker.isLocked {
                    CGWarpMouseCursorPosition(locker.anchorPoint)
                    return nil
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) else {
            return
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    private func tearDown() {
        if isLocked {
            isLocked = false
            CGDisplayShowCursor(CGMainDisplayID())
        }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
            self.eventTap = nil
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            self.runLoopSource = nil
        }
    }
}
