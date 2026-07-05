import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State private var isRecording = false
    @State private var keyMonitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            GroupBox("Hotkey") {
                HStack(spacing: 12) {
                    Text(isRecording ? "Press your new shortcut\u{2026}" : store.hotkeyDisplay)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .frame(minWidth: 140)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isRecording ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06))
                        )
                    Button(isRecording ? "Cancel" : "Change\u{2026}") {
                        isRecording ? stopRecording() : startRecording()
                    }
                    Button("Reset") {
                        stopRecording()
                        store.resetHotkey()
                    }
                    Spacer()
                }
                .padding(8)
            }

            GroupBox("Prompt") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Instructions given to the on-device model. Changes apply to the next proofread automatically.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextEditor(text: $store.instructions)
                        .font(.system(size: 12))
                        .frame(minHeight: 180)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                    HStack {
                        Spacer()
                        Button("Reset to Default") { store.resetInstructions() }
                    }
                }
                .padding(8)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        isRecording = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(53) { // Escape cancels
                stopRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard !flags.isEmpty else { return nil } // require at least one modifier
            store.setHotkey(keyCode: UInt32(event.keyCode), nsFlags: flags)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(store: SettingsStore.shared))
            let w = NSWindow(contentViewController: hosting)
            w.title = "ProofreadAnywhere Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
