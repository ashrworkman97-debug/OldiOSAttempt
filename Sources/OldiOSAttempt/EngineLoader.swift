import Foundation
import Darwin

enum EngineError: LocalizedError {
    case notFound
    case missingEntryPoint(String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "Could not find libqemu-ios-bridge.dylib. Put it in Contents/Frameworks."
        case .missingEntryPoint(let name):
            return "The engine adapter is missing required entry point: \(name)"
        }
    }
}

final class EngineLoader {
    private var handle: UnsafeMutableRawPointer?

    func load() throws {
        guard handle == nil else { return }
        let candidates = [
            Bundle.main.privateFrameworksPath.map { "\($0)/libqemu-ios-bridge.dylib" },
            Bundle.main.bundlePath + "/Contents/MacOS/libqemu-ios-bridge.dylib",
            FileManager.default.currentDirectoryPath + "/libqemu-ios-bridge.dylib"
        ].compactMap { $0 }

        for path in candidates where FileManager.default.fileExists(atPath: path) {
            handle = dlopen(path, RTLD_NOW | RTLD_LOCAL)
            if handle != nil { break }
        }
        guard let loaded = handle else { throw EngineError.notFound }

        guard dlsym(loaded, "oldios_bridge_abi_version") != nil else {
            dlclose(loaded)
            handle = nil
            throw EngineError.missingEntryPoint("oldios_bridge_abi_version")
        }
    }

    deinit {
        if let handle { dlclose(handle) }
    }
}
