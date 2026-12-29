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
- `qemu_ios_ui_key_mac` — optional macOS virtual-keycode forwarding from the macOS extras ABI.
- `qemu_ios_ui_reset` — optional guest reset control.
- `qemu_ios_ui_quit` — requests QEMU shutdown.

The C structs and function signatures were checked against the upstream public headers on 2026-12-29. The app intentionally uses the real upstream symbols rather than an invented adapter ABI.

## Catalina engine build

`scripts/build-qemu-engine-catalina.sh /path/to/qemu-ios` is the Intel-Mac build entry point. It creates a dedicated `build-catalina-x86_64` directory, exports a 10.15 deployment target for QEMU and its link, patches the upstream dylib script's single hardcoded 12.0 compile flag (keeping a `.catalina-backup` beside it), builds `qemu-system-arm`, relinks the dylib, and rejects an output that is not x86_64 with a 10.15 minimum.

The upstream checkout still needs its documented patched-FFmpeg, GLib and pixman development dependencies. The script does not download firmware or third-party dependencies. It modifies only `contrib/macos-app/make-dylib-macos.sh` in the supplied checkout; restore the `.catalina-backup` to undo that local patch.

This is a build recipe, not a claim that the engine has already been compiled or runtime-tested on Catalina. A deployment-target check cannot detect every use of a newer API; a real boot test on macOS 10.15 is still required.

## Remaining compatibility work

The upstream macOS dylib script compiles its app-facing C sources with `-mmacosx-version-min=12.0`. Catalina is 10.15, so the engine needs a genuine compatibility build. Lowering that flag alone is not proof of compatibility: linked libraries and any APIs used by QEMU or its macOS glue must also support 10.15.

Next steps:

1. Pin the upstream commit used for the engine.
2. Audit availability of APIs introduced after 10.15 and replace/guard them.
3. Test the built dylib and a real guest boot on a Catalina Intel Mac.

## Runtime safety

QEMU's main loop is started once per process. The UI runs it off the main AppKit thread so the window remains responsive. Input is sent only after the upstream readiness function reports the guest loop is active.


## Input, reset, and boot profiles

The AppKit display view forwards key-down and key-up events using NSEvent macOS virtual keycodes through the optional `qemu_ios_ui_key_mac` entry point. The function is resolved optionally because older compatible engine builds may not export it; mouse/touch and hardware buttons remain available. The Reset control similarly uses the upstream `qemu_ios_ui_reset` symbol when exported. Both symbols are resolved optionally, so an older API-compatible engine can still load without them. The display view must have keyboard focus (click the emulated screen) before Mac key events are forwarded.

Boot profiles are deliberately conservative. Every discovered machine gets an automatic profile that leaves QEMU's board defaults intact. The documented iPod touch 2G machine (`iPod-Touch`) additionally gets a verified S5L8720 profile that passes `bootrom`, `nand`, `nandrw`, and `nor`. Firmware paths are always selected by the user; no ROMs are bundled and no unverified property sets are guessed for other boards.
