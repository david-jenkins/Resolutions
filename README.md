# Resolutions

<img src="Icon/icon.png" alt="Resolutions app icon: two retro pixel-art computers" width="256">

A menu-bar app for switching display resolutions on Apple Silicon Macs (macOS 13 or later).

- One section per display, named as macOS names it
- A resolution submenu with the current mode ticked; HiDPI modes are marked ⚡️, and modes at the display's native resolution "(native)"
- A refresh-rate submenu for the current resolution
- Show All Modes: also lists modes macOS doesn't recommend for the desktop, each refresh rate separately
- Launch at Login
- Changes are saved, so they last after a restart

Uses only public CoreGraphics and AppKit APIs.

## Download

Get `Resolutions-<version>.zip` from the [latest release](https://github.com/david-jenkins/Resolutions/releases/latest), unzip it and move `Resolutions.app` to Applications.

The app isn't notarized, so macOS blocks it the first time you open it.
Go to **System Settings → Privacy & Security** and click **Open Anyway**.

## Build

    ./build.sh
    cp -R build/Resolutions.app /Applications/

The app is signed ad hoc, which is enough to run it on the Mac that built it.
To give it to others, sign with a Developer ID (`SIGN_ID="Developer ID Application: …" ./build.sh`) and notarize it.

## Licence

MIT. See [LICENSE](LICENSE).
