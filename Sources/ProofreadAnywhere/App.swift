import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hotkeyManager: HotkeyManager!
    private let overlayController = OverlayController()
    private let settingsWindowController = SettingsWindowController()
    private var currentTask: Task<Void, Never>?
    private var hotkeyMenuItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        debugLog("applicationDidFinishLaunching start")
        TextCapture.requestAccessibility()

        let store = SettingsStore.shared

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.title = "PA"

        let menu = NSMenu()
        hotkeyMenuItem = NSMenuItem(title: "ProofreadAnywhere (\(store.hotkeyDisplay))", action: nil, keyEquivalent: "")
        menu.addItem(hotkeyMenuItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings\u{2026}", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu

        hotkeyManager = HotkeyManager { [weak self] in
            self?.handleHotkey()
        }
        hotkeyManager.register(keyCode: store.hotkeyKeyCode, modifiers: store.hotkeyModifiers)

        store.onHotkeyChange = { [weak self] in
            guard let self else { return }
            self.hotkeyManager.register(keyCode: store.hotkeyKeyCode, modifiers: store.hotkeyModifiers)
            self.hotkeyMenuItem.title = "ProofreadAnywhere (\(store.hotkeyDisplay))"
        }

        Proofreader.prewarm()
    }

    @objc private func openSettings() {
        settingsWindowController.show()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func handleHotkey() {
        debugLog("handleHotkey called, taskRunning=\(currentTask != nil)")
        guard currentTask == nil else { return }
        let anchor = TextCapture.selectionScreenRect()
        debugLog("selection anchor: \(anchor.map { "\($0)" } ?? "nil")")
        overlayController.showLoading(anchor: anchor, onCancel: { [weak self] in
            self?.currentTask?.cancel()
            self?.currentTask = nil
        })
        currentTask = Task {
            await self.runPipeline()
            self.currentTask = nil
        }
    }

    private func runPipeline() async {
        guard let original = await TextCapture.captureSelectedText() else {
            debugLog("capture returned nil")
            overlayController.showTransient(.error("Couldn't get the selected text"))
            return
        }
        debugLog("captured \(original.count) chars: \(String(original.prefix(80)))")
        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            debugLog("captured text empty after trim")
            overlayController.showTransient(.error("Nothing selected"))
            return
        }

        let corrected: String
        do {
            corrected = try await Proofreader.proofread(original)
            debugLog("proofread ok, \(corrected.count) chars: \(String(corrected.prefix(80)))")
        } catch is CancellationError {
            debugLog("proofread cancelled")
            return
        } catch {
            debugLog("proofread failed: \(error)")
            overlayController.showTransient(.error("Proofreading failed"))
            return
        }

        guard !Task.isCancelled else {
            debugLog("cancelled after proofread")
            return
        }

        guard corrected != trimmed else {
            debugLog("no changes suggested")
            overlayController.showTransient(.noChanges)
            return
        }

        debugLog("showing result overlay")
        overlayController.showResult(
            original: original,
            corrected: corrected,
            onAccept: {
                Task {
                    await TextCapture.writeBack(original: original, corrected: corrected)
                    debugLog("writeBack completed")
                }
            }
        )
    }
}

@main
struct ProofreadAnywhereApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
