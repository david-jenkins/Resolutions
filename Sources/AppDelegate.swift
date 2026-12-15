import AppKit
import ServiceManagement

/// Carries the display and mode a menu item switches to.
private final class ModeChoice: NSObject {
    let display: Display
    let mode: DisplayMode

    init(display: Display, mode: DisplayMode) {
        self.display = display
        self.mode = mode
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private let showAllModesKey = "ShowAllModes"

    private var showAllModes: Bool {
        get { UserDefaults.standard.bool(forKey: showAllModesKey) }
        set { UserDefaults.standard.set(newValue, forKey: showAllModesKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "display", accessibilityDescription: "Resolutions")
        image?.isTemplate = true
        item.button?.image = image
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    // The menu is rebuilt each time it opens, so displays plugged in or
    // removed since the last time are always shown correctly.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        for display in Display.active() {
            addSection(for: display, to: menu)
            menu.addItem(.separator())
        }

        let showAll = NSMenuItem(title: "Show All Modes", action: #selector(toggleShowAllModes), keyEquivalent: "")
        showAll.target = self
        showAll.state = showAllModes ? .on : .off
        menu.addItem(showAll)

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        let about = NSMenuItem(title: "About Resolutions", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        menu.addItem(NSMenuItem(title: "Quit Resolutions", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    // MARK: - Display sections

    private func addSection(for display: Display, to menu: NSMenu) {
        menu.addItem(header(display.name))

        let allModes = display.modes()
        let current = display.currentMode(in: allModes)
        let modes = allModes.filter { showAllModes || $0.isUsable }

        let resolutions = NSMenuItem(title: current?.resolutionLabel ?? "Resolution", action: nil, keyEquivalent: "")
        resolutions.submenu = resolutionMenu(for: display, modes: modes, current: current)
        menu.addItem(resolutions)

        if let current, let refresh = refreshItem(for: display, modes: modes, current: current) {
            menu.addItem(refresh)
        }
    }

    /// One item per resolution. A resolution offered at several refresh rates
    /// uses the current rate if it has it, otherwise the fastest. With Show
    /// All Modes on, every mode is listed separately with its refresh rate.
    private func resolutionMenu(for display: Display, modes: [DisplayMode], current: DisplayMode?) -> NSMenu {
        let submenu = NSMenu()
        let sorted = modes.sorted(by: DisplayMode.menuOrder)

        if showAllModes {
            for mode in sorted {
                let title = [mode.resolutionLabel, mode.refreshLabel].compactMap { $0 }.joined(separator: ", ")
                let item = modeItem(title, display: display, mode: mode)
                item.state = mode.id == current?.id ? .on : .off
                submenu.addItem(item)
            }
            return submenu
        }

        var seen = Set<SizeKey>()
        for mode in sorted where seen.insert(mode.sizeKey).inserted {
            let sameSize = sorted.filter { $0.sizeKey == mode.sizeKey }
            let chosen = current.flatMap { cur in sameSize.first { $0.hasSameRefreshRate(as: cur) } } ?? mode
            let item = modeItem(chosen.resolutionLabel, display: display, mode: chosen)
            item.state = chosen.sizeKey == current?.sizeKey ? .on : .off
            submenu.addItem(item)
        }
        return submenu
    }

    /// The refresh rates offered at the current resolution. Greyed out when
    /// there is only one; left out when the display reports no rate.
    private func refreshItem(for display: Display, modes: [DisplayMode], current: DisplayMode) -> NSMenuItem? {
        guard let title = current.refreshLabel else { return nil }

        var rates: [DisplayMode] = []
        for mode in modes.sorted(by: DisplayMode.menuOrder)
        where mode.sizeKey == current.sizeKey && mode.refreshLabel != nil
            && !rates.contains(where: { $0.hasSameRefreshRate(as: mode) }) {
            rates.append(mode.hasSameRefreshRate(as: current) ? current : mode)
        }

        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        guard rates.count > 1 else {
            item.isEnabled = false
            return item
        }
        let submenu = NSMenu()
        for mode in rates {
            let rateItem = modeItem(mode.refreshLabel ?? "", display: display, mode: mode)
            rateItem.state = mode.hasSameRefreshRate(as: current) ? .on : .off
            submenu.addItem(rateItem)
        }
        item.submenu = submenu
        return item
    }

    private func header(_ title: String) -> NSMenuItem {
        if #available(macOS 14, *) {
            return .sectionHeader(title: title)
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func modeItem(_ title: String, display: Display, mode: DisplayMode) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(selectMode(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = ModeChoice(display: display, mode: mode)
        return item
    }

    // MARK: - Actions

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? ModeChoice else { return }
        do {
            try choice.display.apply(choice.mode)
        } catch {
            showError("Couldn't change the resolution of \(choice.display.name).", error)
        }
    }

    @objc private func toggleShowAllModes() {
        showAllModes.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            showError("Couldn't change Launch at Login.", error)
        }
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    @objc private func showAbout() {
        activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits()])
    }

    private func credits() -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        let text = NSMutableAttributedString(
            string: "Switch display resolutions from the menu bar.\nInspired by ",
            attributes: attributes)
        var link = attributes
        link[.link] = URL(string: "https://github.com/avibrazil/RDM")
        text.append(NSAttributedString(string: "RDM", attributes: link))
        text.append(NSAttributedString(string: ".", attributes: attributes))
        return text
    }

    private func showError(_ message: String, _ error: Error) {
        activate()
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    private func activate() {
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
