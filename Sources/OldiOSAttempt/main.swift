import AppKit
import Foundation

@main
enum OldiOSAttemptApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
        _ = delegate
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private let engine = EngineLoader()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = EmulatorViewController(engine: engine)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "OldiOSAttempt"
        window.center()
        window.contentViewController = controller
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

final class DeviceScreenView: NSView {
    private var image: NSImage?
    private var imageRect = NSRect.zero
    var onTouch: ((Int32, Double, Double) -> Void)?
    var onKey: ((Int, Bool) -> Void)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    func showFrame(_ data: Data, width: Int, height: Int) {
        guard let provider = CGDataProvider(data: data as CFData) else { return }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue |
                                CGBitmapInfo.byteOrder32Little.rawValue)
        guard let cgImage = CGImage(width: width, height: height,
                                    bitsPerComponent: 8, bitsPerPixel: 32,
                                    bytesPerRow: width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: info, provider: provider,
                                    decode: nil, shouldInterpolate: false,
                                    intent: .defaultIntent) else { return }
        image = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
        needsDisplay = true
    }

    private func sendTouch(_ phase: Int32, event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard imageRect.width > 0, imageRect.height > 0 else { return }
        if phase == 0 && !imageRect.contains(point) { return }
        let x = Double((point.x - imageRect.minX) / imageRect.width)
        let y = Double((point.y - imageRect.minY) / imageRect.height)
        onTouch?(phase, min(1, max(0, x)), min(1, max(0, y)))
    }

    override func keyDown(with event: NSEvent) { onKey?(Int(event.keyCode), true) }
    override func keyUp(with event: NSEvent) { onKey?(Int(event.keyCode), false) }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self); sendTouch(0, event: event) }
    override func mouseDragged(with event: NSEvent) { sendTouch(1, event: event) }
    override func mouseUp(with event: NSEvent) { sendTouch(2, event: event) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        guard let image else { return }
        let imageSize = image.size
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let rect = NSRect(x: (bounds.width - size.width) / 2,
                          y: (bounds.height - size.height) / 2,
                          width: size.width, height: size.height)
        imageRect = rect
        image.draw(in: rect)
    }
}

final class EmulatorViewController: NSViewController {
    private let engine: EngineLoader
    private let status = NSTextField(labelWithString: "QEMU engine not loaded")
    private let machinePopup = NSPopUpButton()
    private let profilePopup = NSPopUpButton()
    private let profileDetails = NSTextField(labelWithString: "Boot profile will be selected for the chosen device.")
    private let bootHelp = NSTextField(labelWithString: "Choose the base firmware files. Use a new, separate folder for NAND overlay so guest writes stay separate from the base NAND.")
    private let bootromField = NSTextField(string: "")
    private let nandField = NSTextField(string: "")
    private let nandOverlayField = NSTextField(string: "")
    private let norField = NSTextField(string: "")
    private let deviceDetails = NSTextField(labelWithString: "Load a compatible qemu-ios engine to see supported devices.")
    private let display = DeviceScreenView()
    private var statusTimer: Timer?

    init(engine: EngineLoader) {
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    override func loadView() {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let title = NSTextField(labelWithString: "OldiOSAttempt")
        title.font = .boldSystemFont(ofSize: 24)
        let subtitle = NSTextField(labelWithString: "QEMU-based legacy Apple device emulator")
        subtitle.textColor = .secondaryLabelColor

        display.wantsLayer = true
        display.layer?.backgroundColor = NSColor.black.cgColor
        display.layer?.cornerRadius = 14

        machinePopup.addItem(withTitle: "Load the QEMU engine first")
        machinePopup.isEnabled = false
        let loadButton = NSButton(title: "Load Engine", target: self, action: #selector(loadEngine))
        let startButton = NSButton(title: "Start Device", target: self, action: #selector(startDevice))
        let stopButton = NSButton(title: "Stop", target: self, action: #selector(stopDevice))
        let screenshotButton = NSButton(title: "Save Screenshot…", target: self, action: #selector(saveScreenshot))
        let resetButton = NSButton(title: "Reset", target: self, action: #selector(resetDevice))

        let pickerRow = NSStackView(views: [machinePopup, loadButton, startButton, stopButton])
        profilePopup.addItem(withTitle: "Automatic device profile")
        profilePopup.isEnabled = false
        profilePopup.target = self
        profilePopup.action = #selector(profileSelectionChanged)
        let profileRow = NSStackView(views: [NSTextField(labelWithString: "Boot profile"), profilePopup])
        profileRow.orientation = .horizontal
        profileRow.alignment = .centerY
        profileRow.spacing = 10
        profileDetails.textColor = .secondaryLabelColor
        profileDetails.lineBreakMode = .byWordWrapping
        pickerRow.orientation = .horizontal
        pickerRow.alignment = .centerY
        pickerRow.spacing = 10

        let bootromRow = makePathRow(label: "BootROM file", field: bootromField, action: #selector(chooseBootrom))
        let nandRow = makePathRow(label: "NAND folder", field: nandField, action: #selector(chooseNAND))
        let norRow = makePathRow(label: "NOR image", field: norField, action: #selector(chooseNOR))
        let nandOverlayRow = makePathRow(label: "NAND overlay", field: nandOverlayField, action: #selector(chooseNANDOverlay))
        bootHelp.font = .systemFont(ofSize: 11)
        bootHelp.textColor = .secondaryLabelColor

        let home = NSButton(title: "Home", target: self, action: #selector(homeButton))
        let power = NSButton(title: "Power", target: self, action: #selector(powerButton))
        let volumeDown = NSButton(title: "Volume −", target: self, action: #selector(volumeDownButton))
        let volumeUp = NSButton(title: "Volume +", target: self, action: #selector(volumeUpButton))
        let buttons = NSStackView(views: [home, power, volumeDown, volumeUp, resetButton, screenshotButton])
        buttons.orientation = .horizontal
        buttons.spacing = 10

        deviceDetails.textColor = .secondaryLabelColor
        deviceDetails.lineBreakMode = .byWordWrapping
        status.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [title, subtitle, pickerRow, profileRow, profileDetails, bootromRow, nandRow, nandOverlayRow, norRow, bootHelp, deviceDetails, display, buttons, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        display.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -20),
            display.widthAnchor.constraint(equalTo: stack.widthAnchor),
            display.heightAnchor.constraint(equalToConstant: 330),
            deviceDetails.widthAnchor.constraint(equalTo: stack.widthAnchor),
        profileDetails.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        view = root
        engine.onFrame = { [weak self] data, width, height in
            self?.display.showFrame(data, width: width, height: height)
        }
        display.onTouch = { [weak engine] phase, x, y in
            engine?.touch(phase: phase, x: x, y: y)
        }
        display.onKey = { [weak engine] keyCode, down in engine?.key(macKeyCode: keyCode, down: down) }
    }

    private func makePathRow(label: String, field: NSTextField, action: Selector) -> NSStackView {
        let caption = NSTextField(labelWithString: label)
        caption.widthAnchor.constraint(equalToConstant: 125).isActive = true
        field.placeholderString = "Choose a file or folder…"
        field.isEditable = false
        field.lineBreakMode = .byTruncatingMiddle
        let browse = NSButton(title: "Browse…", target: self, action: action)
        let row = NSStackView(views: [caption, field, browse])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        field.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true
        return row
    }

    private func choosePath(for field: NSTextField, directory: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !directory
        panel.canChooseDirectories = directory
        panel.allowsMultipleSelection = false
        panel.prompt = "Use"
        if panel.runModal() == .OK, let url = panel.url { field.stringValue = url.path }
    }

    @objc private func chooseBootrom() { choosePath(for: bootromField, directory: false) }
    @objc private func chooseNAND() { choosePath(for: nandField, directory: true) }
    @objc private func chooseNOR() { choosePath(for: norField, directory: false) }
    @objc private func chooseNANDOverlay() { choosePath(for: nandOverlayField, directory: true) }

    @objc private func loadEngine() {
        do {
            try engine.load()
            machinePopup.removeAllItems()
            machinePopup.addItems(withTitles: engine.devices.map(\.displayName))
            machinePopup.isEnabled = true
            machinePopup.target = self
            machinePopup.action = #selector(machineSelectionChanged)
            status.stringValue = String(format: "Loaded qemu-ios API %u.%u · %d supported devices",
                                        engine.apiVersion >> 16, engine.apiVersion & 0xffff, engine.devices.count)
            updateDeviceDetails()
            updateBootProfiles()
        } catch {
            status.stringValue = error.localizedDescription
        }
    }

    private var selectedDevice: EmulatedDevice? {
        let index = machinePopup.indexOfSelectedItem
        guard index >= 0 && index < engine.devices.count else { return nil }
        return engine.devices[index]
    }

    @objc private func machineSelectionChanged() {
        updateDeviceDetails()
        updateBootProfiles()
    }

    private func updateBootProfiles() {
        guard let device = selectedDevice else { return }
        profilePopup.removeAllItems()
        profilePopup.addItem(withTitle: "Automatic — \(device.machine)")
        if device.machine == "iPod-Touch" {
            profilePopup.addItem(withTitle: "iPod touch 2G — S5L8720 firmware")
        }
        profilePopup.isEnabled = true
        profilePopup.selectItem(at: 0)
        profileSelectionChanged()
    }

    @objc private func profileSelectionChanged() {
        guard let device = selectedDevice else { return }
        if profilePopup.titleOfSelectedItem?.contains("iPod touch 2G") == true && device.machine == "iPod-Touch" {
            profileDetails.stringValue = "S5L8720 profile: select the matching BootROM, physical NAND page directory, a separate writable NAND overlay, and NOR image. Paths remain user-selected."
            bootHelp.stringValue = "This profile passes bootrom, nand, nandrw and nor machine properties. It does not include firmware files."
        } else {
            profileDetails.stringValue = "Automatic profile for \(device.machine): uses QEMU board defaults. Add only firmware files and properties documented for this machine."
            bootHelp.stringValue = "No verified firmware-property preset exists for this device yet; the app will not guess one."
        }
    }

    private func updateDeviceDetails() {
        guard let device = selectedDevice else { return }
        let orientation = device.orientation == 0 ? "portrait" : "landscape"
        let features = [orientation, device.hasCellular ? "cellular" : nil,
                        device.hasUSBHost ? "USB host" : nil,
                        device.hasCompass ? "compass" : nil,
                        device.hasUSBCharger ? "USB charging" : nil].compactMap { $0 }
        let hostFeatures = [engine.supportsKeyboard ? "Mac keyboard input" : nil, engine.supportsReset ? "reset control" : nil].compactMap { $0 }
        deviceDetails.stringValue = "Board: \(device.board) · Screen: \(device.width) × \(device.height) · " + (features + hostFeatures).joined(separator: " · ") + (engine.supportsKeyboard ? " · Click display to type" : "")
    }

    @objc private func startDevice() {
        guard let device = selectedDevice else {
            status.stringValue = "Choose a device after loading the QEMU engine."
            return
        }
        let useTouch2GProfile = profilePopup.titleOfSelectedItem?.contains("iPod touch 2G") == true && device.machine == "iPod-Touch"
        let bootrom = useTouch2GProfile ? bootromField.stringValue : ""
        let nand = useTouch2GProfile ? nandField.stringValue : ""
        let nandOverlay = useTouch2GProfile ? nandOverlayField.stringValue : ""
        let nor = useTouch2GProfile ? norField.stringValue : ""
        let requiredPaths = [("BootROM", bootrom), ("Base NAND", nand),
                             ("NAND overlay", nandOverlay), ("NOR", nor)]
        if useTouch2GProfile, let missing = requiredPaths.first(where: { $0.1.isEmpty }) {
            status.stringValue = "The iPod touch 2G profile requires a selected \(missing.0)."
            return
        }
        let invalid = requiredPaths.filter { !$0.1.isEmpty && !FileManager.default.fileExists(atPath: $0.1) }
        if let missing = invalid.first {
            status.stringValue = "\(missing.0) path does not exist: \(missing.1)"
            return
        }
        if !nand.isEmpty && nand == nandOverlay {
            status.stringValue = "Base NAND and writable NAND overlay must be separate paths."
            return
        }
        do {
            try engine.start(machine: device.machine, bootrom: bootrom, nand: nand, nandOverlay: nandOverlay, nor: nor)
            status.stringValue = "Starting \(device.machine)…"
            startStatusPolling()
        } catch {
            status.stringValue = error.localizedDescription
        }
    }

    private func startStatusPolling() {
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if !self.engine.isRunning {
                self.status.stringValue = "QEMU process stopped."
                self.startButtonEnablement(running: false)
                timer.invalidate()
            }
        }
    }

    @objc private func resetDevice() {
        guard engine.isRunning else { status.stringValue = "Start the device before resetting it."; return }
        engine.reset()
        status.stringValue = engine.supportsReset ? "Reset requested." : "This QEMU engine does not expose reset support."
    }

    @objc private func stopDevice() {
        engine.stop()
        status.stringValue = "Stop requested."
        startButtonEnablement(running: false)
    }

    private func startButtonEnablement(running: Bool) {
        // Keep the engine lifecycle visible in the status line; QEMU itself
        // remains responsible for completing the asynchronous stop request.
        if !running { statusTimer?.invalidate() }
    }

    @objc private func saveScreenshot() {
        guard display.bounds.width > 0, display.bounds.height > 0 else {
            status.stringValue = "The display is not ready for a screenshot."
            return
        }
        let bitmap = display.bitmapImageRepForCachingDisplay(in: display.bounds)
        guard let bitmap else {
            status.stringValue = "Could not capture the emulator display."
            return
        }
        display.cacheDisplay(in: display.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            status.stringValue = "Could not encode screenshot as PNG."
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "OldiOSAttempt-Screenshot.png"
        panel.allowedFileTypes = ["png"]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                status.stringValue = "Screenshot saved: \(url.lastPathComponent)"
            } catch {
                status.stringValue = "Screenshot failed: \(error.localizedDescription)"
            }
        }
    }

    @objc private func homeButton() { engine.button(0, down: true); engine.button(0, down: false) }
    @objc private func powerButton() { engine.button(1, down: true); engine.button(1, down: false) }
    @objc private func volumeUpButton() { engine.button(2, down: true); engine.button(2, down: false) }
    @objc private func volumeDownButton() { engine.button(3, down: true); engine.button(3, down: false) }
}
