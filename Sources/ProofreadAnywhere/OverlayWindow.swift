import AppKit
import SwiftUI

enum WordDiff {
    enum Segment {
        case unchanged(String)
        case removed(String)
        case added(String)
    }

    static func diff(original: String, corrected: String) -> [Segment] {
        let a = original.split(separator: " ").map(String.init)
        let b = corrected.split(separator: " ").map(String.init)
        let n = a.count
        let m = b.count

        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }

        var segments: [Segment] = []
        func append(_ word: String, as kind: (String) -> Segment, merge: (Segment) -> String?) {
            if let last = segments.last, let existing = merge(last) {
                segments[segments.count - 1] = kind(existing + " " + word)
            } else {
                segments.append(kind(word))
            }
        }

        var i = 0, j = 0
        while i < n && j < m {
            if a[i] == b[j] {
                append(a[i], as: Segment.unchanged, merge: { if case .unchanged(let s) = $0 { return s } else { return nil } })
                i += 1; j += 1
            } else if lcs[i + 1][j] >= lcs[i][j + 1] {
                append(a[i], as: Segment.removed, merge: { if case .removed(let s) = $0 { return s } else { return nil } })
                i += 1
            } else {
                append(b[j], as: Segment.added, merge: { if case .added(let s) = $0 { return s } else { return nil } })
                j += 1
            }
        }
        while i < n {
            append(a[i], as: Segment.removed, merge: { if case .removed(let s) = $0 { return s } else { return nil } })
            i += 1
        }
        while j < m {
            append(b[j], as: Segment.added, merge: { if case .added(let s) = $0 { return s } else { return nil } })
            j += 1
        }
        return segments
    }
}

enum OverlayState {
    case loading
    case noChanges
    case error(String)
    case result(original: String, corrected: String)
}

struct ShimmerLinesView: View {
    private let lineWidths: [CGFloat] = [388, 340, 250]

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = CGFloat(t.truncatingRemainder(dividingBy: 1.4) / 1.4)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(lineWidths.enumerated()), id: \.offset) { _, width in
                    shimmerLine(width: width, phase: phase)
                }
            }
        }
    }

    private func shimmerLine(width: CGFloat, phase: CGFloat) -> some View {
        Capsule()
            .fill(Color.primary.opacity(0.08))
            .frame(width: width, height: 11)
            .overlay(
                LinearGradient(
                    gradient: Gradient(colors: [
                        .clear,
                        Color.blue.opacity(0.55),
                        Color.purple.opacity(0.55),
                        Color.pink.opacity(0.45),
                        .clear
                    ]),
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: width * 0.7)
                .offset(x: -width * 0.85 + (width * 1.7) * phase)
                .clipShape(Capsule())
            )
            .clipShape(Capsule())
    }
}

@MainActor
final class OverlayModel: ObservableObject {
    @Published var state: OverlayState = .loading
    var onAccept: () -> Void = {}
    var onCancel: () -> Void = {}
}

struct ProofreadOverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "wand.and.stars")
                    .foregroundColor(.accentColor)
                Text("Proofread")
                    .font(.headline)
                Spacer()
            }

            switch model.state {
            case .loading:
                ShimmerLinesView()
                    .padding(.vertical, 8)
                HStack {
                    Spacer()
                    Button("Cancel") { model.onCancel() }
                        .keyboardShortcut(.cancelAction)
                }
            case .noChanges:
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("No changes needed")
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 12)
            case .error(let message):
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text(message)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 12)
            case .result(let original, let corrected):
                ScrollView {
                    diffText(original: original, corrected: corrected)
                        .font(.system(size: 13))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
                HStack {
                    Spacer()
                    Button("Cancel") { model.onCancel() }
                        .keyboardShortcut(.cancelAction)
                    Button("Accept") { model.onAccept() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
    }

    private func diffText(original: String, corrected: String) -> Text {
        WordDiff.diff(original: original, corrected: corrected).reduce(Text("")) { partial, segment in
            switch segment {
            case .unchanged(let s):
                return partial + Text(s + " ")
            case .removed(let s):
                return partial + Text(s + " ").strikethrough().foregroundColor(.red)
            case .added(let s):
                return partial + Text(s + " ").underline().foregroundColor(.green)
            }
        }
    }
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class OverlayController {
    private var panel: NSPanel?
    private var model: OverlayModel?
    private var dismissTask: Task<Void, Never>?

    func showLoading(anchor: NSRect?, onCancel: @escaping () -> Void) {
        close()

        let model = OverlayModel()
        model.state = .loading
        model.onCancel = { [weak self] in
            onCancel()
            self?.close()
        }
        self.model = model

        let hosting = NSHostingView(rootView: ProofreadOverlayView(model: model))
        let size = NSSize(width: 420, height: 260)
        hosting.frame = NSRect(origin: .zero, size: size)

        let panel = KeyablePanel(
            contentRect: hosting.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = hosting
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true

        panel.setFrameOrigin(bestOrigin(for: size, anchor: anchor))

        // Don't take key focus while loading — a simulated Cmd+C must still reach the target app.
        panel.orderFrontRegardless()
        self.panel = panel
    }

    /// Prefer above the selection, flip below when there's no room, always fully on screen.
    private func bestOrigin(for size: NSSize, anchor: NSRect?) -> NSPoint {
        let reference = anchor ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let screen = NSScreen.screens.first { $0.frame.intersects(reference) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let gap: CGFloat = 12

        var origin = NSPoint(x: reference.midX - size.width / 2, y: reference.maxY + gap)
        if origin.y + size.height > visible.maxY {
            origin.y = reference.minY - size.height - gap
        }

        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        return origin
    }

    func showResult(original: String, corrected: String, onAccept: @escaping () -> Void) {
        guard let model, let panel else { return }
        model.state = .result(original: original, corrected: corrected)
        model.onAccept = { [weak self] in
            self?.close()
            onAccept()
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func showTransient(_ state: OverlayState) {
        guard let model else { return }
        model.state = state
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if !Task.isCancelled {
                self?.close()
            }
        }
    }

    func close() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.close()
        panel = nil
        model = nil
    }
}
