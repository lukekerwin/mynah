import AppKit
import Combine
import SwiftUI

@MainActor
final class OverlayModel: ObservableObject {
    enum Phase: Equatable {
        case hidden
        case recording(command: Bool, handsFree: Bool)
        case processing(command: Bool)
        case message(String)
    }

    @Published var phase: Phase = .hidden
    /// Drives the appear/disappear animation separately from `phase`, so the pill
    /// can shrink away before the panel is ordered out.
    @Published var visible = false
    @Published var levels: [Float] = Array(repeating: 0, count: OverlayModel.barCount)

    static let barCount = 16
    /// How often a new bar enters; the audio unit reports levels every ~10 ms,
    /// which is far too fast to read.
    private static let step: TimeInterval = 0.055
    private var pending: Float = 0
    private var lastShift = Date.distantPast
    private var smoothed: Float = 0

    func push(level: Float) {
        // Speech RMS sits around 0.01-0.1. Room noise is ~0.001-0.004 and should
        // read as flat, so the curve starts at 0.005.
        let scaled = min(1, max(0, (log10(max(level, 1e-4)) + 2.3) / 1.6))
        pending = max(pending, scaled)
        let now = Date()
        guard now.timeIntervalSince(lastShift) >= Self.step else { return }
        lastShift = now
        smoothed = smoothed * 0.35 + pending * 0.65
        pending = 0
        levels.removeFirst()
        levels.append(smoothed)
    }

    func resetLevels() {
        levels = Array(repeating: 0, count: Self.barCount)
        pending = 0
        smoothed = 0
        lastShift = .distantPast
    }
}

/// Small floating pill near the bottom of the screen that shows what Mynah is doing.
@MainActor
final class OverlayController {
    let model = OverlayModel()
    private let panel: NSPanel
    private var hideWork: DispatchWorkItem?
    private var orderOutWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 120),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.appearance = NSAppearance(named: .darkAqua)  // the pill is always dark
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: OverlayView(model: model))
        host.frame = panel.contentView!.bounds
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
    }

    func show(_ phase: OverlayModel.Phase) {
        hideWork?.cancel()
        orderOutWork?.cancel()
        if case .recording = phase, model.phase == .hidden { model.resetLevels() }
        let appearing = model.phase == .hidden || !model.visible
        model.phase = phase
        if appearing { position() }
        panel.orderFrontRegardless()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { model.visible = true }
    }

    func flash(_ message: String, seconds: Double = 2.5) {
        show(.message(message))
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func hide() {
        hideWork?.cancel()
        orderOutWork?.cancel()
        withAnimation(.easeIn(duration: 0.16)) { model.visible = false }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.model.visible else { return }
            self.model.phase = .hidden
            self.panel.orderOut(nil)
        }
        orderOutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 18))
    }
}

struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            content
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .fill(Theme.pill)
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
                )
                .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.borderStrong))
                .padding(.horizontal, 18)
                .scaleEffect(model.visible ? 1 : 0.96, anchor: .bottom)
                .opacity(model.visible ? 1 : 0)
                .animation(.easeOut(duration: 0.18), value: model.phase)
            Spacer(minLength: 0).frame(height: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .hidden:
            EmptyView()
        case let .recording(command, handsFree):
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    if command {
                        Image(systemName: "wand.and.stars")
                            .font(Theme.font(13, .semibold)).foregroundStyle(Theme.live)
                    } else {
                        LiveDot(color: Theme.danger)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(command ? "Voice edit" : "Dictation")
                            .font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.pillText)
                        if handsFree {
                            Text("Hands-free").font(Theme.font(11, .medium)).foregroundStyle(Theme.inkSecondary)
                        }
                    }
                }
                Rectangle().fill(Theme.borderStrong).frame(width: 1, height: 22)
                Waveform(levels: model.levels, tint: command ? Theme.live : Theme.peach,
                         barWidth: 2.5, spacing: 2.5, minHeight: 3, maxHeight: 24)
                    .accessibilityHidden(true)
            }
        case let .processing(command):
            HStack(spacing: 10) {
                ThinkingDots(color: command ? Theme.live : Theme.peach)
                Text(command ? "Editing" : "Transcribing")
                    .font(Theme.font(12.5, .medium))
                    .foregroundStyle(Theme.pillText)
            }
        case let .message(text):
            Text(text)
                .font(Theme.font(12.5, .medium))
                .foregroundStyle(Theme.pillText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Three dots lighting in sequence, for the processing state.
private struct ThinkingDots: View {
    var color: Color
    @State private var step = 0
    private let timer = Timer.publish(every: 0.28, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(color).frame(width: 5, height: 5)
                    .opacity(step == i ? 1 : 0.35)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: step)
        .onReceive(timer) { _ in step = (step + 1) % 3 }
    }
}
