# OldiOSAttempt

A native macOS front end for an iOS-device emulation experiment based on [qemu-ios](https://github.com/blake-lucas/qemu-ios).

## Target

- macOS 10.15 Catalina or later
- Intel x86_64 Macs (including the 2012 MacBook Pro)
- Swift + AppKit; no browser wrapper
- QEMU engine kept separate from the UI

## Current status

This is the initial native application scaffold. It builds a real AppKit window and provides an engine-loading boundary. It does **not** yet boot iOS: a Catalina-compatible build of the qemu-ios engine, device machine definitions, and legally obtained firmware/ROM files still need to be integrated and tested.

The app deliberately does not pretend that a generic QEMU build can boot iOS. qemu-ios is a QEMU fork with its own machine support and integration requirements.

## Build

Install Xcode Command Line Tools on the Mac, then:

```sh
chmod +x build.sh
./build.sh
open build/OldiOSAttempt.app
```

The script uses the system Swift compiler and SDK. It creates an Intel app bundle and sets the deployment target to macOS 10.15.

## Engine integration boundary

The app looks for `libqemu-ios-bridge.dylib` beside the app executable or in `Contents/Frameworks`. This is a small adapter library that we will build against the exact public C interface supplied by the selected qemu-ios revision.

The adapter ABI is documented in `Sources/EngineBridge/EngineBridge.h`. Keeping this adapter separate avoids guessing at upstream symbol names and lets the UI remain compatible with Catalina.

## Project layout

- `Sources/OldiOSAttempt/` — native AppKit application
- `Sources/EngineBridge/` — C ABI contract for the QEMU adapter
- `build.sh` — Catalina/Intel app-bundle build
- `docs/ENGINE_PORTING.md` — engine compatibility and integration notes

## Important

No Apple firmware, copyrighted iOS image, or proprietary ROM is included. The project is an emulator front end, not an iOS installation image.
