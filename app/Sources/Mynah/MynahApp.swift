import AppKit
import SwiftUI

/// Pure AppKit entry point: Mynah is a menu bar app whose windows are created on
/// demand, so there is no SwiftUI scene to drive.
@main
@MainActor
enum MynahMain {
    static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.mainMenu = mainMenu()
        app.run()
    }

    /// Standard menus for when the app is frontmost with a window open: the app
    /// menu, Edit (so copy/paste work in text fields) and Window.
    private static func mainMenu() -> NSMenu {
        let menu = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Mynah", action: #selector(AppDelegate.showAbout), keyEquivalent: "")
        appMenu.addItem(withTitle: "Check for Updates…", action: #selector(AppDelegate.checkForUpdates), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Mynah", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Mynah", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        menu.addItem(appItem)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem()
        editItem.submenu = edit
        menu.addItem(editItem)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let windowItem = NSMenuItem()
        windowItem.submenu = window
        menu.addItem(windowItem)
        NSApp.windowsMenu = window
        return menu
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppLog.write("app", "notice", "Mynah \(Updater.currentVersion) launched")
        MainThreadWatchdog.shared.start()
        controller.launch()
    }

    /// Quitting mid-call would cut the recording off; ask first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard controller.meetings?.isRecording == true else { return .terminateNow }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "A call is being recorded"
        alert.informativeText = "Quitting stops the recording. What's been recorded so far is transcribed the next time Mynah opens."
        alert.addButton(withTitle: "Stop Recording and Quit")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
        controller.meetings?.stop(discard: false)
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }

    @objc func showAbout() { controller.showMain(.about) }
    @objc func showSettings() { controller.showMain(.settings) }
    @objc func checkForUpdates() { controller.updater.checkForUpdates() }

    /// Clicking the Dock icon (shown while a window is open) brings the app window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller.showMain()
        return false
    }
}

/// The menu bar dropdown: a small panel rather than a system menu, so it can show
/// state, the hotkey and recent transcripts the way the rest of the app does.
struct MenuPanel: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: EngineClient
    @ObservedObject var history: HistoryStore

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 18).padding(.vertical, 15)
                .background(Theme.sidebar)
            RowDivider()

            ViewThatFits(in: .vertical) {
                actions.fixedSize(horizontal: false, vertical: true)
                ScrollView { actions }
            }
            RowDivider()

            HStack(spacing: 0) {
                tool("macwindow", "Open Mynah") { open(.home) }
                tool("checklist", "Setup guide") { controller.showOnboarding(); dismiss() }
                tool("power", "Quit Mynah") { NSApp.terminate(nil) }
            }
            .padding(6)
            .background(Theme.sidebar)
        }
        .frame(width: 364)
        .frame(maxHeight: (NSScreen.main?.visibleFrame.height ?? 768) - 16)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.canvas)
        .font(Theme.body)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.borderStrong))
        .padding(1)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !controller.accessibilityOK || !controller.microphoneOK {
                MenuAction(symbol: "exclamationmark.triangle.fill", tint: Theme.liveInk, title: "Permissions needed",
                           detail: permissionDetail, trailing: "chevron.right") {
                    controller.showOnboarding(); dismiss()
                }
                .padding(.vertical, 4)
                .background(Theme.liveSoft)
            }

            if let meetings = controller.meetings {
                MenuMeetingSection(meetings: meetings, settings: settings, open: open, dismiss: dismiss)
            }

            RowDivider()
            recent
            if MeetingProbe.enabled {
                RowDivider()
                debugActions
            }
        }
    }

    private var permissionDetail: String {
        switch (controller.microphoneOK, controller.accessibilityOK) {
        case (false, false): return "Allow Microphone and Accessibility access."
        case (false, true): return "Allow Microphone access to dictate."
        default: return "Allow Accessibility to type into other apps."
        }
    }

    @ViewBuilder private var recent: some View {
        if history.recent.isEmpty {
            Text("Recent dictations will appear here.")
                .font(Theme.body).foregroundStyle(Theme.inkSecondary)
                .padding(18)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text("Recent dictations").font(Theme.editorial(19)).foregroundStyle(Theme.ink)
                    Spacer(minLength: 4)
                    Button("Paste last") { controller.pasteLast(); dismiss() }.buttonStyle(.accent)
                    Button("All history") { open(.history) }
                        .buttonStyle(.plain)
                        .font(Theme.font(12, .medium)).foregroundStyle(Theme.accent)
                        .padding(.leading, 4)
                }
                VStack(spacing: 0) {
                    ForEach(history.recent.prefix(4)) { entry in
                        if entry.id != history.recent.first?.id {
                            RowDivider().padding(.horizontal, 12)
                        }
                        MenuTranscript(entry: entry)
                    }
                }
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.border))
            }
            .padding(16)
        }
    }

    private func tool(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(Theme.accent).frame(height: 16)
                Text(label).font(Theme.caption).foregroundStyle(Theme.ink)
            }.frame(maxWidth: .infinity).padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MynahMark(size: 19)
                Text("Mynah").font(Theme.editorial(22)).foregroundStyle(Theme.ink)
                Spacer()
                EngineStatusBadge(engine: engine)
            }
            switch engine.status {
            case .ready:
                HStack(spacing: 6) {
                    Text("Hold")
                    HotkeyCap(choice: settings.data.hotkey, size: 12)
                    Text("to dictate")
                }
                .foregroundStyle(Theme.inkSecondary)
            case .failed, .downloading:
                Text(engine.status.summary).font(Theme.caption).foregroundStyle(Theme.inkSecondary).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if case .failed = engine.status {
                    Button("Restart engine") { controller.startEngine() }.buttonStyle(.quiet)
                }
                if case .downloading(_, let done, let total) = engine.status, total > 0 {
                    ProgressView(value: Double(done), total: Double(total)).tint(Theme.accent)
                }
            default:
                EmptyView()
            }
        }
    }

    /// Phase-0 probe tools, only with `defaults write com.lukekerwin.mynah MynahMeetingProbe -bool YES`.
    @ViewBuilder private var debugActions: some View {
        let probe = controller.probe
        MenuAction(symbol: "ladybug", title: probe.logging ? "Stop logging audio processes" : "Log audio processes") {
            probe.toggleLogging()
        }
        MenuAction(symbol: "ladybug", title: probe.recording ? "Stop recording Teams + mic" : "Record Teams + mic") {
            probe.toggleRecording()
        }
        MenuAction(symbol: "ladybug", title: probe.watchingTiles ? "Stop watching Teams participants" : "Watch Teams participants") {
            probe.toggleTileWatch()
        }
        MenuAction(symbol: "ladybug", title: "Dump Teams accessibility tree") {
            probe.dumpTeamsAccessibility()
        }
        MenuAction(symbol: "ladybug", title: "Import probe recording as meeting…") {
            dismiss()
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
            NSApp.activate(ignoringOtherApps: true)
            if panel.runModal() == .OK, let url = panel.url { controller.meetings?.importProbe(url) }
        }
        MenuAction(symbol: "ladybug", title: "Open meetings log") {
            if !FileManager.default.fileExists(atPath: MeetingProbe.logURL.path) { probe.write("log opened") }
            NSWorkspace.shared.open(MeetingProbe.logURL)
        }
    }

    private func open(_ page: Page) {
        controller.showMain(page)
        dismiss()
    }

    private func dismiss() {
        controller.statusBar?.hide()
    }
}

/// What the call recorder is doing, with the controls that matter right now.
private struct MenuMeetingSection: View {
    @ObservedObject var meetings: MeetingController
    @ObservedObject var settings: SettingsStore
    var open: (Page) -> Void
    var dismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch meetings.state {
            case let .recording(r):
                recording(r)
            case .asking:
                MenuAction(symbol: "phone.fill", tint: Theme.liveInk, title: "Teams call in progress",
                           detail: "Record and transcribe it on this Mac?") {
                    meetings.recordAskedCall()
                }
            case .idle:
                Menu {
                    ForEach(meetings.audioApps()) { app in
                        Button(app.name) { meetings.startManual(app); dismiss() }
                    }
                } label: {
                    MenuActionLabel(symbol: "record.circle", title: "Record a meeting",
                                    detail: "Pick the app that's playing the call.", trailing: "chevron.right")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
            default:
                EmptyView()
            }
            if settings.data.meetings.enabled || hasMeetings {
                HStack(spacing: 0) {
                    MenuAction(symbol: Page.meetings.symbol, title: Page.meetings.title) { open(.meetings) }
                    Rectangle().fill(Theme.border).frame(width: 1, height: 18)
                    MenuAction(symbol: Page.todos.symbol, title: Page.todos.title) { open(.todos) }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var hasMeetings: Bool { (try? meetings.store.hasMeetings()) == true }

    private func recording(_ r: MeetingController.Recording) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                LiveDot(color: Theme.danger).padding(.top, 3)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("Recording").font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                        Text(meetings.elapsed).font(Theme.caption.monospacedDigit()).foregroundStyle(Theme.inkSecondary)
                    }
                    Text(r.title).font(Theme.caption).foregroundStyle(Theme.inkSecondary).lineLimit(1)
                    if let note = statusNote(r) {
                        Text(note).font(Theme.caption).foregroundStyle(Theme.liveInk)
                    }
                }
            }
            HStack(spacing: 8) {
                Button(r.paused ? "Resume mic" : "Pause mic") { meetings.togglePauseMic() }.buttonStyle(.quiet)
                Button("Stop") { meetings.stop(discard: false); dismiss() }.buttonStyle(.quiet)
                Spacer(minLength: 0)
                Button("Open") { meetings.showMeetings(focus: r.meetingID); dismiss() }.buttonStyle(.quiet)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }

    private func statusNote(_ r: MeetingController.Recording) -> String? {
        if meetings.permissionProblem { return "Can't hear the call: allow System Audio Recording." }
        if r.paused { return "Your mic is paused." }
        if meetings.teamsMuted == true, settings.data.meetings.teamsMuteDetection { return "Muted in Teams, not recording you." }
        return nil
    }
}

private struct MenuAction: View {
    var symbol: String
    var tint: Color = Theme.inkSecondary
    var title: String
    var detail: String?
    var trailing: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            MenuActionLabel(symbol: symbol, tint: tint, title: title, detail: detail, trailing: trailing)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct MenuActionLabel: View {
    var symbol: String
    var tint: Color = Theme.inkSecondary
    var title: String
    var detail: String?
    var trailing: String?
    @State private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(Theme.font(14)).foregroundStyle(tint).frame(width: 20)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                if let detail { Text(detail).font(Theme.caption).foregroundStyle(Theme.inkSecondary) }
            }
            Spacer()
            if let trailing {
                Image(systemName: trailing).font(Theme.font(10, .semibold)).foregroundStyle(Theme.inkTertiary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(hover ? Theme.border.opacity(0.5) : .clear))
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

private struct MenuTranscript: View {
    var entry: HistoryEntry
    @State private var hover = false
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(entry.text, forType: .string)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                    .font(Theme.body).foregroundStyle(Theme.ink).lineSpacing(2).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(copied ? "Copied" : "Copy").font(Theme.font(11.5, .medium))
                    .foregroundStyle(copied ? Theme.ok : Theme.accent).frame(width: 40, alignment: .trailing)
            }
            .padding(.horizontal, 10).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(hover ? Theme.border.opacity(0.5) : .clear))
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Red (non-template, so the menu bar keeps its colour) recording dot.
let recordingDot: NSImage = {
    let config = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
    let image = NSImage(systemSymbolName: "record.circle.fill", accessibilityDescription: "Recording meeting")?
        .withSymbolConfiguration(config) ?? NSImage()
    image.isTemplate = false
    return image
}()
