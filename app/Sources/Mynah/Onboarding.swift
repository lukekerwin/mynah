import AppKit
import SwiftUI

/// First-run setup: permissions, model download progress, the Globe-key tip,
/// and a box to try dictation in. Reopen any time from the menu bar.
@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?

    func show(controller: AppController) {
        if window == nil {
            let view = OnboardingView(controller: controller, settings: controller.settings, engine: controller.engine) {
                [weak self] in self?.close()
            }
            let host = NSHostingController(rootView: view)
            host.safeAreaRegions = []
            let window = NSWindow(contentViewController: host)
            window.title = "Welcome to Mynah"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.moveOnscreenIfNeeded()
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }
}

struct OnboardingView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: EngineClient
    var onDone: () -> Void
    @State private var practice = ""

    var body: some View {
        HStack(spacing: 0) {
            practicePane
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Set up Mynah").font(Theme.title).foregroundStyle(Theme.ink)
                    Spacer()
                    let complete = [controller.microphoneOK, controller.accessibilityOK, engine.status == .ready]
                        .filter { $0 }.count
                    Text("\(complete) of 3 complete").font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                }

                ViewThatFits(in: .vertical) {
                    steps.fixedSize(horizontal: false, vertical: true)
                    ScrollView { steps }
                }
                .frame(maxHeight: .infinity, alignment: .top)

                HStack {
                    Text(allSet ? "You’re all set." : "You can finish setup later from the menu bar.")
                        .font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                    Spacer()
                    Button(allSet ? "Start dictating" : "Finish later") {
                        settings.data.onboarded = true
                        onDone()
                    }
                    .buttonStyle(AccentButtonStyle(prominent: allSet))
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 28).padding(.top, 38).padding(.bottom, 26)
        }
        .frame(width: 844, height: 556)
        .background(Theme.canvas)
        .ignoresSafeArea()
        .font(Theme.body)
    }

    private var steps: some View {
        VStack(spacing: 16) {
            step(symbol: "mic", done: controller.microphoneOK, title: "Allow the microphone",
                 detail: "Mynah uses your microphone for dictation.") {
                Button("Allow") {
                    Task {
                        if !(await Permissions.requestMicrophone()) { Permissions.openSettings("Privacy_Microphone") }
                    }
                }
                .buttonStyle(.accent)
            }
            step(symbol: "accessibility", done: controller.accessibilityOK, title: "Allow Accessibility",
                 detail: controller.accessibilityOK
                    ? "Mynah can use your shortcut and type into other apps."
                    : "Turn on Mynah in the list to use your shortcut and type into other apps.") {
                Button("Open System Settings") {
                    Permissions.promptAccessibility()
                    Permissions.openSettings("Privacy_Accessibility")
                }
                .buttonStyle(.accent)
            }
            modelsStep
            if settings.data.hotkey == .fn {
                step(symbol: "globe", done: false, optional: true, title: "Free up the Globe key",
                     detail: "In Keyboard Settings, choose “Do Nothing” for “Press Globe key to”.") {
                    Button("Keyboard Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
                    }
                    .buttonStyle(.quiet)
                }
            }
        }
    }

    private var practicePane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                MynahMark(size: 21)
                Text("Mynah").font(Theme.editorial(24)).foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 24).padding(.top, 43)
            Text("Your voice stays on this Mac.")
                .foregroundStyle(Theme.inkSecondary)
                .padding(.horizontal, 24).padding(.top, 12)
            Spacer()
            SoundLines().frame(height: 100)
            Spacer()
            practiceBox.padding(.horizontal, 24).padding(.bottom, 26)
        }
        .frame(width: 296)
        .background(Theme.sidebar)
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.border).frame(width: 1) }
    }

    private var allSet: Bool {
        controller.microphoneOK && controller.accessibilityOK && engine.status == .ready
    }

    @ViewBuilder private var modelsStep: some View {
        let status = engine.status
        step(symbol: "arrow.down.circle", done: status == .ready, title: "Download speech and language models",
             detail: modelsDetail(status)) {
            if case .failed = status {
                Button("Retry") { controller.startEngine() }.buttonStyle(.accent)
            }
        } extra: {
            if case let .downloading(_, done, total) = status, total > 0 {
                ProgressView(value: Double(done), total: Double(total)).tint(Theme.accent)
            } else if status.isBusy {
                ProgressView().progressViewStyle(.linear).tint(Theme.accent)
            }
        }
    }

    private func modelsDetail(_ status: EngineClient.Status) -> String {
        switch status {
        case .ready: return "Ready to use offline."
        case .downloading(_, _, let total) where total > 0: return status.summary
        case .failed: return status.summary
        case .settingUp: return "Installing the engine (one time, about a minute)."
        default: return "\(status.sentence) The one-time download is about 9 GB."
        }
    }

    private var practiceBox: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Try it").font(Theme.editorial(21)).foregroundStyle(Theme.ink)
            HStack(spacing: 6) {
                Text("Hold")
                HotkeyCap(choice: settings.data.hotkey, size: 12)
                Text("while you speak.")
            }
            .foregroundStyle(Theme.inkSecondary)
            TextEditor(text: $practice)
                .font(Theme.body)
                .foregroundStyle(Theme.ink)
                .frame(height: 134)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.borderStrong))
                .accessibilityLabel("Try dictation")
        }
    }

    private func step<Accessory: View, Extra: View>(symbol: String, done: Bool, optional: Bool = false,
                                                    title: String, detail: String,
                                                    @ViewBuilder accessory: () -> Accessory,
                                                    @ViewBuilder extra: () -> Extra = { EmptyView() }) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : symbol)
                .font(Theme.font(16)).foregroundStyle(done ? Theme.ok : Theme.accent).frame(width: 20)
                .accessibilityLabel(done ? "Complete" : "Pending")
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title).font(Theme.heading).foregroundStyle(Theme.ink)
                    if optional {
                        Text("Optional").font(Theme.caption).foregroundStyle(Theme.inkTertiary)
                    }
                }
                Text(detail).font(Theme.body).foregroundStyle(Theme.inkSecondary)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                extra()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !done { accessory().fixedSize() }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.border))
    }
}
