# OldiOSAttempt

A native macOS front end for [qemu-ios](https://github.com/samhenrigold/qemu-ios), the QEMU fork for legacy Apple devices.

## Current features

- Native AppKit window (not a browser wrapper)
- Loads the upstream `libqemu-arm.dylib` directly with `dlopen`
- Requires qemu-ios API 2.6+ (framebuffer API support)
- Discovers supported machine names and screen/feature metadata through the upstream device-info API
- Starts the QEMU event loop on a background thread
- Receives and displays copied BGRA framebuffer frames
- Sends Home, Power, volume, and Mac keyboard events through the upstream UI API
- Reset control using the upstream QEMU reset entry point
- Per-device boot profile selector: verified iPod touch 2G profile plus safe QEMU-default profiles for other detected machines
- Stop request through the upstream QEMU UI API
- File/folder pickers for BootROM, base NAND, writable NAND overlay, and NOR image
- Passes selected boot media as machine properties to QEMU, including the separate writable NAND overlay (`nandrw`)
- Validates selected paths before starting and prevents using the same folder for base NAND and its writable overlay
- Updates board, display resolution, scale, orientation, and hardware capability details when the selected device changes
- Saves the current emulator display as a PNG screenshot

## Target and build

- macOS 10.15 Catalina or later, Intel x86_64
- Swift + AppKit
- Intel x86_64 app bundle with a verified macOS 10.15 deployment target

```sh
chmod +x build.sh
./build.sh
open build/OldiOSAttempt.app
bash scripts/verify-catalina.sh build/OldiOSAttempt.app
```

Set `QEMU_IOS_DYLIB=/path/to/libqemu-arm.dylib` while building to bundle the engine in `Contents/Frameworks`. Otherwise, place it there manually. To build the engine on the Intel Mac, use `scripts/build-qemu-engine-catalina.sh /path/to/qemu-ios`; see `docs/ENGINE_PORTING.md` for its dependency requirements and limitations.

## Engine compatibility

The upstream C interface is defined in `contrib/ios-app/qemu-ios-ui.h` and the macOS additions in `contrib/macos-app/qemu-macos-extras.h`. This app uses the upstream machine discovery, main-loop, framebuffer, button, quit, and readiness entry points.

The upstream dylib build script currently hardcodes a macOS 12.0 deployment target. It cannot be treated as a Catalina build merely by copying it: the engine and every linked dependency need to be built/tested for 10.15. See `docs/ENGINE_PORTING.md`.

## Current limitations

Boot media can now be selected in the app. For the documented iPod Touch 2G profile, choose the S5L8720 BootROM file, extracted base NAND directory (containing the NAND page files), a separate writable NAND overlay directory, and NOR image. These are passed as `-M iPod-Touch,bootrom=…,nand=…,nandrw=…,nor=…` with `-audio driver=none`. Keep the base NAND read-only and use a new overlay directory for guest writes. Other machines may require different machine properties; a complete per-model profile catalog is still pending. No firmware or proprietary ROM images are bundled. QEMU can be started only once per app process.

No Apple firmware or proprietary ROMs are included. Keyboard forwarding and reset depend on the optional symbols being present in the loaded engine. The iPod touch 2G preset is the only firmware-property profile currently verified; other machines use QEMU defaults until their properties are documented and checked.
