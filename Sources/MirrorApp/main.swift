import AppKit
import AVFoundation

// MARK: - Camera preview view

/// NSView backed by an AVCaptureVideoPreviewLayer.
final class CameraView: NSView {
    private let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        previewLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    var session: AVCaptureSession? {
        get { previewLayer.session }
        set { previewLayer.session = newValue }
    }

    func setMirrored(_ mirrored: Bool) {
        guard let conn = previewLayer.connection else { return }
        if conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = mirrored
        }
    }

    override func layout() {
        super.layout()
        previewLayer.frame = bounds
        // Round the corners to match the popover chrome.
        previewLayer.cornerRadius = 10
        previewLayer.masksToBounds = true
    }
}

// MARK: - Hover-tracking root view

/// Fades an overlay control in while the pointer is inside the preview.
final class HoverRootView: NSView {
    private var overlays: [NSView] = []
    private var tracking: NSTrackingArea?

    func register(_ overlay: NSView) { overlays.append(overlay) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds,
                               options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    private func fade(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for o in overlays { o.animator().alphaValue = alpha }
        }
    }

    override func mouseEntered(with event: NSEvent) { fade(to: 1) }
    override func mouseExited(with event: NSEvent) { fade(to: 0) }
}

// MARK: - Popover content controller

final class MirrorViewController: NSViewController {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "app.mirror.session")
    private var cameraView: CameraView!
    private var statusLabel: NSTextField!
    private var cameraButton: NSButton!
    private var currentInput: AVCaptureDeviceInput?
    private var currentDeviceID: String?
    private var configured = false
    private var mirrored = true

    private let glassSize: CGFloat = 26
    private let glassInset: CGFloat = 8

    override func loadView() {
        let root = HoverRootView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))

        cameraView = CameraView(frame: root.bounds)
        cameraView.autoresizingMask = [.width, .height]
        cameraView.session = session
        root.addSubview(cameraView)

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.alignment = .center
        statusLabel.frame = NSRect(x: 16, y: 100, width: 288, height: 60)
        statusLabel.autoresizingMask = [.width, .minYMargin, .maxYMargin]
        statusLabel.isHidden = true
        root.addSubview(statusLabel)

        addControls(to: root)

        self.view = root
    }

    private func addControls(to root: NSView) {
        // Flip button — bottom right.
        let flip = makeGlassButton(symbol: "arrow.left.arrow.right",
                                   tooltip: "Flip horizontally", action: #selector(flipTapped))
        addGlassOverlay(button: flip, alignRight: true, to: root)

        // Camera selector — bottom left.
        cameraButton = makeGlassButton(symbol: "video", tooltip: "Switch camera",
                                       action: #selector(cameraTapped))
        addGlassOverlay(button: cameraButton, alignRight: false, to: root)
    }

    private func makeGlassButton(symbol: String, tooltip: String, action: Selector) -> NSButton {
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: glassSize, height: glassSize))
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.imagePosition = .imageOnly
        button.title = ""
        let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            .applying(.init(hierarchicalColor: .white))
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(cfg)
        button.contentTintColor = .white
        button.target = self
        button.action = action
        button.toolTip = tooltip
        return button
    }

    private func addGlassOverlay(button: NSButton, alignRight: Bool, to root: NSView) {
        let x = alignRight ? root.bounds.width - glassSize - glassInset : glassInset
        let frame = NSRect(x: x, y: glassInset, width: glassSize, height: glassSize)

        let overlay: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.cornerRadius = glassSize / 2
            glass.contentView = button
            overlay = glass
        } else {
            let blur = NSVisualEffectView(frame: frame)
            blur.material = .hudWindow
            blur.blendingMode = .withinWindow
            blur.state = .active
            blur.wantsLayer = true
            blur.layer?.cornerRadius = glassSize / 2
            blur.layer?.masksToBounds = true
            blur.layer?.borderWidth = 0.5
            blur.layer?.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
            button.frame = blur.bounds
            button.autoresizingMask = [.width, .height]
            blur.addSubview(button)
            overlay = blur
        }
        overlay.autoresizingMask = [alignRight ? .minXMargin : .maxXMargin, .maxYMargin]
        overlay.alphaValue = 0          // hidden until hover
        root.addSubview(overlay)
        (root as? HoverRootView)?.register(overlay)
    }

    @objc private func flipTapped() { toggleMirror() }

    @objc private func cameraTapped() {
        let cams = Self.availableCameras()
        let menu = NSMenu()
        if cams.isEmpty {
            menu.addItem(withTitle: "No cameras found", action: nil, keyEquivalent: "")
        }
        for cam in cams {
            let item = NSMenuItem(title: cam.localizedName,
                                  action: #selector(selectCamera(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = cam
            item.state = (cam.uniqueID == currentDeviceID) ? .on : .off
            menu.addItem(item)
        }
        let origin = NSPoint(x: 0, y: cameraButton.bounds.height + 6)
        menu.popUp(positioning: nil, at: origin, in: cameraButton)
    }

    @objc private func selectCamera(_ sender: NSMenuItem) {
        guard let device = sender.representedObject as? AVCaptureDevice else { return }
        switchCamera(to: device)
    }

    // Called when the popover opens.
    func startCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            showStatus("Requesting camera access…")
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    granted ? self?.configureAndRun() : self?.showStatus("Camera access denied.\nEnable it in System Settings ▸ Privacy ▸ Camera.")
                }
            }
        default:
            showStatus("Camera access denied.\nEnable it in System Settings ▸ Privacy ▸ Camera.")
        }
    }

    func stopCamera() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    func toggleMirror() {
        mirrored.toggle()
        cameraView.setMirrored(mirrored)
    }

    static func availableCameras() -> [AVCaptureDevice] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        if #available(macOS 14.0, *) {
            types.append(contentsOf: [.external, .continuityCamera, .deskViewCamera])
        }
        return AVCaptureDevice.DiscoverySession(
            deviceTypes: types, mediaType: .video, position: .unspecified).devices
    }

    private func configureAndRun() {
        hideStatus()
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                    ?? Self.availableCameras().first
                    ?? AVCaptureDevice.default(for: .video)
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                if let device,
                   let input = try? AVCaptureDeviceInput(device: device),
                   self.session.canAddInput(input) {
                    self.session.addInput(input)
                    self.currentInput = input
                    self.currentDeviceID = device.uniqueID
                    self.configured = true
                }
                self.session.commitConfiguration()
            }
            if self.configured && !self.session.isRunning {
                self.session.startRunning()
                DispatchQueue.main.async { self.cameraView.setMirrored(self.mirrored) }
            } else if !self.configured {
                DispatchQueue.main.async { self.showStatus("No camera found.") }
            }
        }
    }

    func switchCamera(to device: AVCaptureDevice) {
        guard device.uniqueID != currentDeviceID else { return }
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            if let cur = self.currentInput { self.session.removeInput(cur) }
            if let input = try? AVCaptureDeviceInput(device: device),
               self.session.canAddInput(input) {
                self.session.addInput(input)
                self.currentInput = input
                self.currentDeviceID = device.uniqueID
            } else if let cur = self.currentInput {
                self.session.addInput(cur)   // restore on failure
            }
            self.session.commitConfiguration()
            DispatchQueue.main.async { self.cameraView.setMirrored(self.mirrored) }
        }
    }

    private func showStatus(_ text: String) {
        statusLabel.stringValue = text
        statusLabel.isHidden = false
    }
    private func hideStatus() { statusLabel.isHidden = true }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let mirrorVC = MirrorViewController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = AppDelegate.rearViewMirrorImage()
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.contentViewController = mirrorVC
        popover.contentSize = NSSize(width: 320, height: 240)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp {
            showMenu()
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            mirrorVC.startCamera()
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Flip", action: #selector(flip), keyEquivalent: "m").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mirror", action: #selector(quit), keyEquivalent: "q").target = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil // restore left-click behavior afterwards
    }

    @objc private func flip() { mirrorVC.toggleMirror() }
    @objc private func quit() { NSApp.terminate(nil) }

    /// A drawn car rear-view mirror, angled, with two diagonal glare
    /// stripes punched out and a ball-knob windshield mount on top.
    static func rearViewMirrorImage() -> NSImage {
        let size = NSSize(width: 22, height: 16)
        let img = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current else { return false }

            NSColor.black.setFill()

            // Windshield mount: stem + ball, drawn first (sits behind nothing).
            let stem = NSBezierPath(roundedRect: NSRect(x: 9.6, y: 9.5, width: 2.4, height: 4.0),
                                    xRadius: 1.1, yRadius: 1.1)
            stem.fill()
            NSBezierPath(ovalIn: NSRect(x: 8.7, y: 12.2, width: 3.4, height: 3.4)).fill()

            // Mirror body — rounded rect.
            let bodyRect = NSRect(x: 1.3, y: 2.5, width: 19.4, height: 8.4)
            let body = NSBezierPath(roundedRect: bodyRect, xRadius: 2.6, yRadius: 2.6)
            body.fill()

            // Punch two diagonal glare stripes out of the body (transparent).
            ctx.saveGraphicsState()
            body.setClip()
            ctx.compositingOperation = .clear
            let stripe = NSBezierPath()
            stripe.lineWidth = 1.5
            stripe.lineCapStyle = .round
            stripe.move(to: NSPoint(x: 5.0, y: 3.2));  stripe.line(to: NSPoint(x: 10.0, y: 10.2))
            stripe.move(to: NSPoint(x: 8.0, y: 3.2));  stripe.line(to: NSPoint(x: 13.0, y: 10.2))
            stripe.stroke()
            ctx.restoreGraphicsState()

            return true
        }
        img.isTemplate = true
        return img
    }

    // Release the camera as soon as the preview closes.
    func popoverDidClose(_ notification: Notification) {
        mirrorVC.stopCamera()
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
app.run()
