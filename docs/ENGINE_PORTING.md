# qemu-ios engine porting notes

The UI and the emulation engine are intentionally separate. The selected upstream is https://github.com/blake-lucas/qemu-ios.

## Required work

1. Pin a specific qemu-ios commit and inspect its shipped UI header and macOS glue.
2. Build the engine for Intel x86_64 with a macOS 10.15 deployment target.
3. Resolve APIs introduced after Catalina and replace or conditionally compile them.
4. Implement `libqemu-ios-bridge.dylib` against the upstream C interface. Export at minimum `oldios_bridge_abi_version()` from `EngineBridge.h`.
5. Add machine discovery, guest lifecycle, framebuffer delivery, and touch/button input only after confirming the upstream API signatures.
6. Test on the target 2012 Intel MacBook Pro.

## Compatibility warning

An upstream build script targeting macOS 12.0 cannot be used unchanged for Catalina. Lowering the deployment target alone is not sufficient: every linked dependency and API call must also support 10.15.

## Current limitation

This repository currently contains the native UI scaffold and adapter contract only. It does not contain a QEMU binary, a bootable machine, iOS firmware, or a working device implementation.
