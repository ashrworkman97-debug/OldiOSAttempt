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
    private var engine = EngineLoader()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "OldiOSAttempt"
        window.center()
        window.contentView = EmulatorViewController(engine: engine).view
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

final class EmulatorViewController: NSViewController {
    private let engine: EngineLoader
    private let status = NSTextField(labelWithString: "QEMU engine not loaded")
    private let display = NSView()

    init(engine: EngineLoader) {
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    override func loadView() {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let heading = NSTextField(labelWithString: "iOS device")
        heading.font = .boldSystemFont(ofSize: 18)

        display.wantsLayer = true
        display.layer?.backgroundColor = NSColor.black.cgColor
        display.layer?.cornerRadius = 12

        status.textColor = .secondaryLabelColor

        let loadButton = NSButton(title: "Load QEMU Engine", target: self, action: #selector(loadEngine))
        let homeButton = NSButton(title: "Home", target: self, action: #selector(home))
        let powerButton = NSButton(title: "Power", target: self, action: #selector(power))
        let volumeDown = NSButton(title: "Volume −", target: self, action: #selector(volumeDownAction))
        let volumeUp = NSButton(title: "Volume +", target: self, action: #selector(volumeUpAction))

        let controls = NSStackView(views: [loadButton, homeButton, powerButton, volumeDown, volumeUp])
        controls.orientation = .horizontal
        controls.distribution = .fill
        controls.spacing = 10

        let stack = NSStackView(views: [heading, display, controls, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        display.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -24),
            display.widthAnchor.constraint(equalTo: stack.widthAnchor),
            display.heightAnchor.constraint(equalToConstant: 480)
        ])
        view = root
    }

    @objc private func loadEngine() {
        do {
            try engine.load()
            status.stringValue = "Adapter loaded. Machine startup is not implemented yet."
        } catch {
            status.stringValue = error.localizedDescription
        }
    }

    @objc private func home() { status.stringValue = "Home input requires a running guest." }
    @objc private func power() { status.stringValue = "Power input requires a running guest." }
    @objc private func volumeDownAction() { status.stringValue = "Volume input requires a running guest." }
    @objc private func volumeUpAction() { status.stringValue = "Volume input requires a running guest." }
}
