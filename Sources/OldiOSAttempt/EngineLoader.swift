import AppKit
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
    var displayName: String { "\(machine) — \(width) × \(height)" }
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
            return String(format: "Unsupported qemu-ios API version 0x%08x. This build requires qemu-ios API 2.6 or newer.", version)
        case .noMachines:
            return "The QEMU engine loaded, but it did not report any supported iOS devices."
        }
    }
}

private let oldIOSFrameCallback: @convention(c) (UnsafeMutableRawPointer?) -> Void = { opaque in
    guard let opaque else { return }
    Unmanaged<EngineLoader>.fromOpaque(opaque).takeUnretainedValue().receiveFrame()
}

final class EngineLoader {
    private var handle: UnsafeMutableRawPointer?
    private var mainFunction: (@convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32)?
    private var buttonFunction: (@convention(c) (Int32, Bool) -> Void)?
    private var keyFunction: (@convention(c) (Int32, Bool) -> Void)?
    private var resetFunction: (@convention(c) () -> Void)?
    private var touchFunction: (@convention(c) (Int32, Int32, Double, Double) -> Void)?
    private var quitFunction: (@convention(c) () -> Void)?
    private var readyFunction: (@convention(c) () -> Bool)?
    private var attachFunction: (@convention(c) (@convention(c) (UnsafeMutableRawPointer?) -> Void, UnsafeMutableRawPointer?) -> Void)?
    private var frameFunction: (@convention(c) (UnsafeMutablePointer<UnsafeRawPointer?>?, UnsafeMutablePointer<Int32>?, UnsafeMutablePointer<Int32>?, UnsafeMutablePointer<UInt64>?) -> Bool)?
    private var frameSerial: UInt64 = 0
    private(set) var devices: [EmulatedDevice] = []
    private(set) var apiVersion: UInt32 = 0
    private(set) var isRunning = false
    var onFrame: ((Data, Int, Int) -> Void)?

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
        apiVersion = versionFn()
        let major = apiVersion >> 16
        let minor = apiVersion & 0xffff
        guard major == 2 && minor >= 6 else { throw EngineError.incompatibleAPI(apiVersion) }

        let infoFn: (@convention(c) (Int32) -> UnsafePointer<QemuIosDeviceInfo>?) = try symbol("qemu_ios_device_info_at", as: (@convention(c) (Int32) -> UnsafePointer<QemuIosDeviceInfo>?).self)
        mainFunction = try symbol("qemu_ios_main", as: (@convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32).self)
        buttonFunction = try symbol("qemu_ios_ui_button", as: (@convention(c) (Int32, Bool) -> Void).self)
        keyFunction = optionalSymbol("qemu_ios_ui_key_mac", as: (@convention(c) (Int32, Bool) -> Void).self)
        resetFunction = optionalSymbol("qemu_ios_ui_reset", as: (@convention(c) () -> Void).self)
        touchFunction = try symbol("qemu_ios_ui_touch", as: (@convention(c) (Int32, Int32, Double, Double) -> Void).self)
        quitFunction = try symbol("qemu_ios_ui_quit", as: (@convention(c) () -> Void).self)
        readyFunction = try symbol("qemu_ios_ui_ready", as: (@convention(c) () -> Bool).self)
        attachFunction = try symbol("qemu_ios_ui_attach", as: (@convention(c) (@convention(c) (UnsafeMutableRawPointer?) -> Void, UnsafeMutableRawPointer?) -> Void).self)
        frameFunction = try symbol("qemu_ios_ui_frame", as: (@convention(c) (UnsafeMutablePointer<UnsafeRawPointer?>?, UnsafeMutablePointer<Int32>?, UnsafeMutablePointer<Int32>?, UnsafeMutablePointer<UInt64>?) -> Bool).self)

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

    private func optionalSymbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    private func symbol<T>(_ name: String, as type: T.Type) throws -> T {
        guard let handle, let address = dlsym(handle, name) else {
            throw EngineError.missingSymbol(name)
        }
        return unsafeBitCast(address, to: type)
    }

    func start(machine: String, bootrom: String, nand: String, nandOverlay: String, nor: String) throws {
        guard !isRunning else { return }
        guard let mainFunction, devices.contains(where: { $0.machine == machine }) else {
            throw EngineError.noMachines
        }
        attachFunction?(oldIOSFrameCallback, Unmanaged.passUnretained(self).toOpaque())

        var machineOption = machine
        if !bootrom.isEmpty { machineOption += ",bootrom=\(bootrom)" }
        if !nand.isEmpty { machineOption += ",nand=\(nand)" }
        if !nandOverlay.isEmpty { machineOption += ",nandrw=\(nandOverlay)" }
        if !nor.isEmpty { machineOption += ",nor=\(nor)" }
        let arguments = ["qemu-ios", "-M", machineOption, "-audio", "driver=none"]
        let pointers = arguments.map { strdup($0)! }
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

    fileprivate func receiveFrame() {
        guard let frameFunction else { return }
        var pixels: UnsafeRawPointer?
        var width: Int32 = 0
        var height: Int32 = 0
        var serial = frameSerial
        guard frameFunction(&pixels, &width, &height, &serial),
              let pixels, width > 0, height > 0 else { return }
        frameSerial = serial
        let byteCount = Int(width) * Int(height) * 4
        let data = Data(bytes: pixels, count: byteCount)
        DispatchQueue.main.async { [weak self] in
            self?.onFrame?(data, Int(width), Int(height))
        }
    }

    func touch(phase: Int32, x: Double, y: Double) {
        guard readyFunction?() == true else { return }
        touchFunction?(0, phase, x, y)
    }

    func button(_ button: Int32, down: Bool) {
        guard readyFunction?() == true else { return }
        buttonFunction?(button, down)
    }

    func key(macKeyCode: Int, down: Bool) {
        guard readyFunction?() == true else { return }
        keyFunction?(Int32(macKeyCode), down)
    }

    var supportsKeyboard: Bool { keyFunction != nil }
    var supportsReset: Bool { resetFunction != nil }

    func reset() {
        guard readyFunction?() == true else { return }
        resetFunction?()
    }

    func stop() {
        guard readyFunction?() == true else { return }
        quitFunction?()
    }

    deinit {
        if let handle { dlclose(handle) }
    }
}
