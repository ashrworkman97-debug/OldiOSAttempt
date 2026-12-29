# qemu-ios integration

The current upstream repository is https://github.com/samhenrigold/qemu-ios (the maintained source fork). Its public app ABI is in:

- `contrib/ios-app/qemu-ios-ui.h`
- `contrib/macos-app/qemu-macos-extras.h`

## ABI used by this app

- `qemu_ios_api_version` — requires API 2.6 or newer because frame retrieval was introduced in 2.6.
- `qemu_ios_device_info_at` — enumerates supported machines and their screen metadata.
- `qemu_ios_main` — starts QEMU on a dedicated background thread.
- `qemu_ios_ui_ready` — guards guest input until QEMU is running.
- `qemu_ios_ui_button` — forwards Home, Power, and volume button events.
- `qemu_ios_ui_quit` — requests QEMU shutdown.

The C structs and function signatures were checked against the upstream public headers on 2026-12-29. The app intentionally uses the real upstream symbols rather than an invented adapter ABI.

## Catalina engine build work still required

The upstream macOS dylib script compiles its app-facing C sources with `-mmacosx-version-min=12.0`. Catalina is 10.15, so the engine needs a genuine compatibility build. Lowering that flag alone is not proof of compatibility: linked libraries and any APIs used by QEMU or its macOS glue must also support 10.15.

Next steps:

1. Pin the upstream commit used for the engine.
2. Build x86_64 dependencies and QEMU with a 10.15 deployment target.
3. Audit availability of APIs introduced after 10.15 and replace/guard them.
4. Make the upstream dylib script accept a deployment-target setting and verify every linked Mach-O minimum OS version.
5. Add per-machine boot profiles for firmware and NAND paths. The first iPod touch 2G setup exposes BootROM, base NAND, writable NAND overlay, and NOR-image pickers. The base NAND stays separate from guest writes.
6. Test on a Catalina Intel Mac.

## Runtime safety

QEMU's main loop is started once per process. The UI runs it off the main AppKit thread so the window remains responsive. Input is sent only after the upstream readiness function reports the guest loop is active.
