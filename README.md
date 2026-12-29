# OldiOSAttempt

A native macOS front end for [qemu-ios](https://github.com/samhenrigold/qemu-ios), the QEMU fork for legacy Apple devices.

## Current features

- Native AppKit window (not a browser wrapper)
- Loads the upstream `libqemu-arm.dylib` directly with `dlopen`
- Checks the qemu-ios C API major version
- Discovers supported machine names and screen/feature metadata through the upstream device-info API
- Selects a machine and starts the QEMU event loop on a background thread
- Sends Home, Power, and volume button events through the upstream UI API
- Stop request through the upstream QEMU UI API

## Target

- macOS 10.15 Catalina or later
- Intel x86_64
- Swift + AppKit
- Upstream qemu-ios engine built for the same architecture and macOS deployment target

## Build the app

```sh
chmod +x build.sh
./build.sh
open build/OldiOSAttempt.app
```

Put a compatible `libqemu-arm.dylib` in `OldiOSAttempt.app/Contents/Frameworks/` (or beside the app executable) before running it. The build script does not download or build QEMU automatically yet.

## Engine compatibility

The upstream C interface is defined in `contrib/ios-app/qemu-ios-ui.h` and the macOS additions in `contrib/macos-app/qemu-macos-extras.h`. This app currently uses the stable machine discovery, main-loop, button, quit, and readiness entry points.

The upstream dylib build script currently hardcodes a macOS 12.0 deployment target. It cannot be treated as a Catalina build merely by copying it: the engine and every linked dependency need to be built/tested for 10.15. See `docs/ENGINE_PORTING.md`.

## Current limitations

The display framebuffer is not connected yet. The initial machine launch uses only `-M <machine>`; firmware, NAND, storage, and other per-device boot arguments still need to be supplied. A successful UI launch therefore does not yet mean iOS will boot. QEMU is a one-run-per-process engine, as documented by upstream.

No Apple firmware or proprietary ROMs are included.
