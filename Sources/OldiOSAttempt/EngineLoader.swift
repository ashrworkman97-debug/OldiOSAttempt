import Foundation
import Darwin

struct QemuIosDeviceInfo {
    let machine: UnsafePointer<CChar>?
    let board: UnsafePointer<CChar>?
    let screenWidth: Int32
    let screenHeight: Int32
    let screenScale: Int32
    let defaultOrientation: Int32
    let hasCellular: Bool
    let hasUSBHost: Bool
    let hasCompass: Bool
    let hasUSBCharger: Bool
    let panelMin: Int32
    let panelMaxWidth: Int32
    let panelMaxHeight: Int32
    let panelWidthStep: Int32
    let panelMaxPixels: Int32
}

struct EmulatedDevice: Identifiable {
    let machine: String
    let board: String
    let width: Int
    let height: Int
    let scale: Int
    let orientation: Int
    let hasCellular: Bool
    let hasUSBHost: Bool
    let hasCompass: Bool
    let hasUSBCharger: Bool
    var id: String { machine }

    var displayName: String {
        "\(machine) — \(width) × \(height)"
    }
}

enum EngineError: LocalizedError {
    case notFound([String])
    case missingSymbol(String)
    case incompatibleAPI(UInt32)
    case noMachines

    var errorDescription: String? {
        switch self {
        case .notFound(let paths):
            return "QEMU engine not found. Checked: " + paths.joined(separator: ", ")
        case .missingSymbol(let name):
            return "The QEMU engine is missing the required symbol \(name)."
        case .incompatibleAPI(let version):
            return String(format: "Unsupported qemu-ios API version 0x%08x. This build expects API 2.x.", version)
        case .noMachines:
            return "The QEMU engine loaded, but it did not report any supported iOS devices."
        }
    }
}

final class EngineLoader {
    private var handle: UnsafeMutableRawPointer?
    private var mainFunction: (@convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32)?
    private var buttonFunction: (@convention(c) (Int32, Bool) -> Void)?
    private var quitFunction: (@convention(c) () -> Void)?
    private var readyFunction: (@convention(c) () -> Bool)?
    private(set) var devices: [EmulatedDevice] = []
    private(set) var apiVersion: UInt32 = 0
    private(set) var isRunning = false

    func load() throws {
        guard handle == nil else { return }
        let candidates = [
            Bundle.main.privateFrameworksPath.map { "\($0)/libqemu-arm.dylib" },
            Bundle.main.bundlePath + "/Contents/MacOS/libqemu-arm.dylib",
            FileManager.default.currentDirectoryPath + "/libqemu-arm.dylib"
        ].compactMap { $0 }

        var loaded: UnsafeMutableRawPointer?
        for path in candidates where FileManager.default.fileExists(atPath: path) {
            loaded = dlopen(path, RTLD_NOW | RTLD_LOCAL)
            if loaded != nil { break }
        }
        guard let library = loaded else { throw EngineError.notFound(candidates) }
        handle = library

        let versionFn: (@convention(c) () -> UInt32) = try symbol("qemu_ios_api_version", as: (@convention(c) () -> UInt32).self)
        let infoFn: (@convention(c) (Int32) -> UnsafePointer<QemuIosDeviceInfo>?) = try symbol("qemu_ios_device_info_at", as: (@convention(c) (Int32) -> UnsafePointer<QemuIosDeviceInfo>?).self)
        mainFunction = try symbol("qemu_ios_main", as: (@convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32).self)
        buttonFunction = try symbol("qemu_ios_ui_button", as: (@convention(c) (Int32, Bool) -> Void).self)
        quitFunction = try symbol("qemu_ios_ui_quit", as: (@convention(c) () -> Void).self)
        readyFunction = try symbol("qemu_ios_ui_ready", as: (@convention(c) () -> Bool).self)

        apiVersion = versionFn()
        guard (apiVersion >> 16) == 2 else { throw EngineError.incompatibleAPI(apiVersion) }

        var found: [EmulatedDevice] = []
        for index in 0..<128 {
            guard let pointer = infoFn(Int32(index)) else { break }
            let info = pointer.pointee
            guard let machinePtr = info.machine else { continue }
            found.append(EmulatedDevice(
                machine: String(cString: machinePtr),
                board: info.board.map { String(cString: $0) } ?? "unknown",
                width: Int(info.screenWidth), height: Int(info.screenHeight),
                scale: Int(info.screenScale), orientation: Int(info.defaultOrientation),
                hasCellular: info.hasCellular, hasUSBHost: info.hasUSBHost,
                hasCompass: info.hasCompass, hasUSBCharger: info.hasUSBCharger
            ))
        }
        guard !found.isEmpty else { throw EngineError.noMachines }
        devices = found
    }

    private func symbol<T>(_ name: String, as type: T.Type) throws -> T {
        guard let handle, let address = dlsym(handle, name) else {
            throw EngineError.missingSymbol(name)
        }
        return unsafeBitCast(address, to: type)
    }

    func start(machine: String) throws {
        guard !isRunning else { return }
        guard let mainFunction else { throw EngineError.missingSymbol("qemu_ios_main") }
        guard devices.contains(where: { $0.machine == machine }) else {
            throw EngineError.noMachines
        }

        // qemu-ios owns its event loop until the guest exits. Keep argv alive
        // for the entire call, which runs on a dedicated background thread.
        let arguments = ["qemu-ios", "-M", machine]
        let pointers = arguments.map { strdup($0) }
        let argv = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: pointers.count)
        for (index, pointer) in pointers.enumerated() { argv[index] = pointer }
        isRunning = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            _ = mainFunction(Int32(pointers.count), argv)
            for pointer in pointers { free(pointer) }
            argv.deallocate()
            DispatchQueue.main.async { self?.isRunning = false }
        }
    }

    func button(_ button: Int32, down: Bool) {
        guard readyFunction?() == true else { return }
        buttonFunction?(button, down)
    }

    func stop() {
        guard readyFunction?() == true else { return }
        quitFunction?()
    }

    deinit {
        if let handle { dlclose(handle) }
    }
}
