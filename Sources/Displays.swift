import AppKit
import CoreGraphics

/// A display mode, wrapping CGDisplayMode with the values the menu needs.
struct DisplayMode {
    let mode: CGDisplayMode
    /// Uses the panel's physical pixels one-to-one, so the image isn't scaled.
    var isNative = false

    /// kDisplayModeNativeFlag from IOKit's IOGraphicsTypes.h.
    static let nativeFlag: UInt32 = 0x0200_0000

    var width: Int { mode.width }
    var height: Int { mode.height }
    var pixelWidth: Int { mode.pixelWidth }
    var pixelHeight: Int { mode.pixelHeight }
    var refreshRate: Double { mode.refreshRate }
    var id: Int32 { mode.ioDisplayModeID }
    var isHiDPI: Bool { pixelWidth > width }
    var isUsable: Bool { mode.isUsableForDesktopGUI() }

    /// Modes with the same size in points and pixels differ only in refresh rate.
    var sizeKey: SizeKey { SizeKey(width: width, height: height, pixelWidth: pixelWidth, pixelHeight: pixelHeight) }

    var resolutionLabel: String {
        "\(width) × \(height)" + (isHiDPI ? " ⚡️" : "") + (isNative ? " (native)" : "")
    }

    var refreshLabel: String? {
        guard refreshRate > 0 else { return nil }
        let rounded = refreshRate.rounded()
        return abs(refreshRate - rounded) < 0.01
            ? "\(Int(rounded)) Hz"
            : String(format: "%.2f Hz", refreshRate)
    }

    func hasSameRefreshRate(as other: DisplayMode) -> Bool {
        abs(refreshRate - other.refreshRate) < 0.01
    }

    /// Largest first; at equal size, HiDPI first; then fastest refresh first.
    static func menuOrder(_ a: DisplayMode, _ b: DisplayMode) -> Bool {
        if a.width != b.width { return a.width > b.width }
        if a.height != b.height { return a.height > b.height }
        if a.pixelWidth != b.pixelWidth { return a.pixelWidth > b.pixelWidth }
        return a.refreshRate > b.refreshRate
    }
}

struct SizeKey: Hashable {
    let width: Int
    let height: Int
    let pixelWidth: Int
    let pixelHeight: Int
}

struct DisplayError: LocalizedError {
    let step: String
    let code: CGError

    var errorDescription: String? { "\(step) failed (CGError \(code.rawValue))." }
}

struct Display {
    let id: CGDirectDisplayID
    let name: String

    /// Active displays, main display first, named as macOS names them.
    @MainActor
    static func active() -> [Display] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        ids = Array(ids.prefix(Int(count)))
        ids.sort { CGDisplayIsMain($0) != 0 && CGDisplayIsMain($1) == 0 }

        var names: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            if let number = screen.deviceDescription[key] as? NSNumber {
                names[number.uint32Value] = screen.localizedName
            }
        }

        return ids.enumerated().map { index, id in
            let fallback = CGDisplayIsMain(id) != 0 ? "Main Display" : "Display \(index + 1)"
            return Display(id: id, name: names[id] ?? fallback)
        }
    }

    /// All modes, including the 1x versions of HiDPI sizes that macOS hides by default,
    /// with the ones at the panel's native pixel size marked.
    func modes() -> [DisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        var modes = (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? [])
            .map { DisplayMode(mode: $0) }

        // Use the modes the display flags as native; if it flags none, assume
        // the native size is the one with the most pixels.
        let flagged = modes.filter { $0.mode.ioFlags & DisplayMode.nativeFlag != 0 }
        let largest = modes.max { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }
        let native = flagged.isEmpty ? (largest.map { [$0] } ?? []) : flagged
        let nativeSizes = Set(native.map { [$0.pixelWidth, $0.pixelHeight] })
        for i in modes.indices where nativeSizes.contains([modes[i].pixelWidth, modes[i].pixelHeight]) {
            modes[i].isNative = true
        }
        return modes
    }

    /// The current mode, taken from modes() when possible so isNative is set.
    func currentMode(in modes: [DisplayMode]) -> DisplayMode? {
        guard let current = CGDisplayCopyDisplayMode(id).map({ DisplayMode(mode: $0) }) else { return nil }
        return modes.first { $0.id == current.id && $0.sizeKey == current.sizeKey } ?? current
    }

    /// Switches mode and saves it, so it is kept after logging out or restarting.
    func apply(_ mode: DisplayMode) throws {
        var config: CGDisplayConfigRef?
        var result = CGBeginDisplayConfiguration(&config)
        guard result == .success, let config else {
            throw DisplayError(step: "Starting the display change", code: result)
        }
        result = CGConfigureDisplayWithDisplayMode(config, id, mode.mode, nil)
        guard result == .success else {
            CGCancelDisplayConfiguration(config)
            throw DisplayError(step: "Choosing the mode", code: result)
        }
        result = CGCompleteDisplayConfiguration(config, .permanently)
        guard result == .success else {
            throw DisplayError(step: "Applying the mode", code: result)
        }
    }
}
