//
//  MouseNavController.swift
//  KeyboardNav
//
//  Created by Alfonso Kim on 30/11/2025.
//

import Cocoa

class MouseNavController {

    // --------------------------
    // MARK: Modes
    // --------------------------
    enum Mode {
        case typing
        case nav
        case manual
    }

    private var mode: Mode = .typing {
        didSet { showHUD("\(modeText)") }
    }

    private var modeText: String {
        switch mode {
        case .typing: return "TYPING MODE"
        case .nav:    return "GRID NAV MODE"
        case .manual: return "MANUAL MODE"
        }
    }

    // --------------------------
    // MARK: State
    // --------------------------

    private var gridMap: [UInt16 : (CGFloat, CGFloat)] = [:]
    private var pressed: Set<UInt16> = []
    private var manualHeld: Set<UInt16> = []

    private let manualSpeed: CGFloat = 20.0

    private var eventTap: CFMachPort?
    private var timer: Timer?

    init() {
        setupGridMap()
    }

    // --------------------------
    // MARK: Start
    // --------------------------

    func start() {
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, refcon in
                let controller = Unmanaged<MouseNavController>.fromOpaque(refcon!).takeUnretainedValue()
                return controller.handle(event: event, type: type, proxy: proxy)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            print("Failed to create event tap")
            return
        }

        eventTap = tap

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        timer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { [weak self] _ in
            self?.tickManual()
        }

        showHUD("TYPING MODE")
    }

    // --------------------------
    // MARK: HUD
    // --------------------------

    var onModeChange: ((String) -> Void)?

    private func showHUD(_ text: String) {
        DispatchQueue.main.async {
            self.onModeChange?(text)
        }
    }

    // --------------------------
    // MARK: Event Handler
    // --------------------------

    private func handle(event: CGEvent, type: CGEventType, proxy: CGEventTapProxy) -> Unmanaged<CGEvent>? {

        guard let keyCode = event.getIntegerValueField(.keyboardEventKeycode) as Int64? else {
            return Unmanaged.passUnretained(event)
        }

        let kc = UInt16(keyCode)
        let isDown = (type == .keyDown)
        let flags = event.flags

        // KEYCODES:
        // control + 7 toggle typing/nav
        // space = 49 toggle nav/manual
        // "\" key = 42
        // i,j,k,l = 34,38,40,37

        // --------------------------
        // CONTROL+7  → typing <-> nav
        // --------------------------
        if kc == 26 && flags.contains(.maskControl) && isDown {
            toggleTypingNav()
            return nil
        }

        // --------------------------
        // Space  → nav <-> manual (only if not typing)
        // --------------------------
        if kc == 49 && isDown {
            if mode != .typing {
                toggleNavManual()
                return nil
            }
        }

        // --------------------------
        // Typing mode: pass keys through
        // --------------------------
        if mode == .typing {
            return Unmanaged.passUnretained(event)
        }

        // --------------------------
        // Clicks: ";" = left, "'" = right
        // (key held = button held, so ";" can drag)
        // --------------------------
        if kc == 41 || kc == 39 {
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                postMouseButton(left: kc == 41, down: isDown)
            }
            return nil
        }

        // --------------------------
        // Grid Navigation
        // --------------------------
        if mode == .nav {
            if gridMap[kc] != nil {
                if isDown {
                    pressed.insert(kc)
                    repositionFromGrid()
                } else {
                    pressed.remove(kc)
                }
                return nil
            }
        }

        // --------------------------
        // Manual Mode
        // --------------------------
        if mode == .manual {
            switch kc {
            case 34, 38, 40, 37: // i j k l
                if isDown { manualHeld.insert(kc) }
                else { manualHeld.remove(kc) }
                return nil

            default:
                break
            }
        }

        return Unmanaged.passUnretained(event)
    }

    // --------------------------
    // MARK: Mode Toggles
    // --------------------------

    private func toggleTypingNav() {
        pressed.removeAll()
        manualHeld.removeAll()

        mode = (mode == .typing) ? .nav : .typing
    }

    private func toggleNavManual() {
        pressed.removeAll()
        manualHeld.removeAll()

        mode = (mode == .nav) ? .manual : .nav
    }

    // --------------------------
    // MARK: Clicks
    // --------------------------

    private func postMouseButton(left: Bool, down: Bool) {
        guard let loc = CGEvent(source: nil)?.location else { return }

        let button: CGMouseButton = left ? .left : .right
        let type: CGEventType
        switch (left, down) {
        case (true, true):   type = .leftMouseDown
        case (true, false):  type = .leftMouseUp
        case (false, true):  type = .rightMouseDown
        case (false, false): type = .rightMouseUp
        }

        CGEvent(mouseEventSource: nil, mouseType: type,
                mouseCursorPosition: loc, mouseButton: button)?
            .post(tap: .cghidEventTap)
    }

    // --------------------------
    // MARK: Grid Movement
    // --------------------------

    private func repositionFromGrid() {
        guard pressed.isEmpty == false else { return }

        var sx: CGFloat = 0
        var sy: CGFloat = 0

        for kc in pressed {
            if let (xf, yf) = gridMap[kc] {
                sx += xf
                sy += yf
            }
        }

        let c = CGFloat(pressed.count)
        moveToGrid(xf: sx/c, yf: sy/c)
    }

    private func moveToGrid(xf: CGFloat, yf: CGFloat) {
        guard let screen = NSScreen.main else { return }
        let f = screen.frame

        let point = CGPoint(
            x: f.origin.x + f.size.width * xf,
            y: f.origin.y + f.size.height * yf
        )

        CGWarpMouseCursorPosition(point)
    }

    // --------------------------
    // MARK: Manual Motion
    // --------------------------

    private func tickManual() {
        guard mode == .manual else { return }
        guard manualHeld.isEmpty == false else { return }

        var dx: CGFloat = 0
        var dy: CGFloat = 0

        // CG coordinates: origin top-left, +y is down
        if manualHeld.contains(34) { dy -= manualSpeed }   // i (up)
        if manualHeld.contains(40) { dy += manualSpeed }   // k (down)
        if manualHeld.contains(38) { dx -= manualSpeed }   // j (left)
        if manualHeld.contains(37) { dx += manualSpeed }   // l (right)

        guard let loc = CGEvent(source: nil)?.location else { return }
        CGWarpMouseCursorPosition(CGPoint(x: loc.x + dx, y: loc.y + dy))
    }

    // --------------------------
    // MARK: Grid Map
    // --------------------------

    private func setupGridMap() {
        // ANSI virtual keycodes (what the event tap actually delivers)
        gridMap = [
            // QWERTY row
            12:(0.0/9.0, 0.0), 13:(1.0/9.0, 0.0), 14:(2.0/9.0, 0.0),  // Q W E
            15:(3.0/9.0, 0.0), 17:(4.0/9.0, 0.0), 16:(5.0/9.0, 0.0),  // R T Y
            32:(6.0/9.0, 0.0), 34:(7.0/9.0, 0.0), 31:(8.0/9.0, 0.0),  // U I O
            35:(9.0/9.0, 0.0),                                        // P

            // Home row
             0:(0.0/8.0, 0.5),  1:(1.0/8.0, 0.5),  2:(2.0/8.0, 0.5),  // A S D
             3:(3.0/8.0, 0.5),  5:(4.0/8.0, 0.5),  4:(5.0/8.0, 0.5),  // F G H
            38:(6.0/8.0, 0.5), 40:(7.0/8.0, 0.5), 37:(8.0/8.0, 0.5),  // J K L

            // Bottom row
             6:(0.0/6.0, 1.0),  7:(1.0/6.0, 1.0),  8:(2.0/6.0, 1.0),  // Z X C
             9:(3.0/6.0, 1.0), 11:(4.0/6.0, 1.0), 45:(5.0/6.0, 1.0),  // V B N
            46:(6.0/6.0, 1.0),                                        // M
        ]
    }
}
