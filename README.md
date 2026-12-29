# OldiOSAttempt

A native macOS front end for [qemu-ios](https://github.com/samhenrigold/qemu-ios), the QEMU fork for legacy Apple devices.

## Current features

- Native AppKit window (not a browser wrapper)
- Loads the upstream `libqemu-arm.dylib` directly with `dlopen`
- Checks the qemu-ios C API major version
- Discovers supported machine names and screen/feature metadata through the upstream device-info API
- Starts the QEMU event loop on a background thread
- Receives and displays copied BGRA framebuffer frames
- Sends Home, Power, and volume button events through the upstream UI API
- Stop request through the upstream QEMU UI API

## Target and build

- macOS 10.15 Catalina or later, Intel x86_64
- Swift + AppKit

```sh
chmod +x build.sh
./build.sh
open build/OldiOSAttempt.app
```

Set `QEMU_IOS_DYLIB=/path/to/libqemu-arm.dylib` while building to bundle the engine in `Contents/Frameworks`. Otherwise, place it there manually.

## Engine compatibility

The upstream C interface is defined in `contrib/ios-app/qemu-ios-ui.h` and the macOS additions in `contrib/macos-app/qemu-macos-extras.h`. This app uses the upstream machine discovery, main-loop, framebuffer, button, quit, and readiness entry points.

The upstream dylib build script currently hardcodes a macOS 12.0 deployment target. It cannot be treated as a Catalina build merely by copying it: the engine and every linked dependency need to be built/tested for 10.15. See `docs/ENGINE_PORTING.md`.

## Current limitations

The initial launch uses only `-M <machine>`. Firmware, NAND, storage, and other per-device boot arguments still need to be supplied. A machine may therefore start QEMU without reaching a bootable iOS screen. The QEMU engine can be started only once per app process, as documented upstream.

No Apple firmware or proprietary ROMs are included.
