import ServiceManagement
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case home, history, meetings, todos, dictionary, snippets, settings, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .history: return "History"
        case .meetings: return "Meetings"
        case .todos: return "To-dos"
        case .dictionary: return "Dictionary"
        case .snippets: return "Snippets"
        case .settings: return "Settings"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "waveform"
        case .history: return "clock"
        case .meetings: return "person.2.wave.2"
        case .todos: return "checklist"
        case .dictionary: return "character.book.closed"
        case .snippets: return "text.badge.plus"
        case .settings: return "slider.horizontal.3"
        case .about: return "info.circle"
        }
    }
}

/// Where to land when the window opens: a page, and for Meetings optionally one meeting.
struct PageRequest {
    var page: Page
    var meeting: MeetingFocus?
}

/// Owns the single app window and lets any part of the app open it on a page.
@MainActor
final class MainWindowController {
    private var window: NSWindow?

    func show(_ page: Page, meeting: MeetingFocus? = nil, controller: AppController) {
        if window == nil {
            let view = MainWindow(controller: controller, settings: controller.settings,
                                  engine: controller.engine, history: controller.history)
            let host = NSHostingController(rootView: view)
            host.safeAreaRegions = []
            let window = NSWindow(contentViewController: host)
            window.title = "Mynah"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 900, height: 620))
            // MYNAH_UI_SIZE=WxH: a taller window for screenshots of long pages.
            if let size = ProcessInfo.processInfo.environment["MYNAH_UI_SIZE"]?.split(separator: "x"), size.count == 2,
               let w = Double(size[0]), let h = Double(size[1]) {
                window.setContentSize(NSSize(width: w, height: h))
                window.center()
            } else {
                // Restore the saved frame; center only the first time.
                if !window.setFrameUsingName("MynahMain") { window.center() }
                window.setFrameAutosaveName("MynahMain")
            }
            self.window = window
        }
        NotificationCenter.default.post(name: .mynahShowPage, object: PageRequest(page: page, meeting: meeting))
        NSApp.activate(ignoringOtherApps: true)
        window?.moveOnscreenIfNeeded()
        window?.makeKeyAndOrderFront(nil)
    }
}

extension NSWindow {
    /// A closed window keeps its frame, so one last shown on a display that's since been
    /// unplugged (undocking, closing the lid) would reopen off every screen: the app
    /// looks like it opened nothing.
    func moveOnscreenIfNeeded() {
        guard !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) else { return }
        center()
    }
}

/// The app window: a sidebar on the left, one page on the right. Replaces the
/// tabbed preferences window so Mynah feels like a product, not a System Settings pane.
struct MainWindow: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: EngineClient
    @ObservedObject var history: HistoryStore
    @State private var page: Page = .home
    @State private var meeting: MeetingFocus?
    private static let top = "top"

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(page: page, meetings: controller.meetings) { item in
                // A sidebar click opens the page from the start: the Meetings list, not
                // the meeting last opened (also when you're already inside a meeting).
                page = item
                meeting = nil
            }
            Rectangle().fill(Theme.border).frame(width: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0).id(Self.top)
                        pageView
                            .padding(.horizontal, 32)
                            .padding(.top, 40)
                            .padding(.bottom, 32)
                            .frame(maxWidth: 850, alignment: .leading)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                // A new page starts fresh; opening or leaving a meeting starts at the top
                // (the list keeps its search and filters).
                .id(page)
                .onChange(of: meeting) { proxy.scrollTo(Self.top, anchor: .top) }
            }
            .background(Theme.canvas)
        }
        .frame(minWidth: 820, minHeight: 560)
        .background(Theme.canvas)
        .ignoresSafeArea()
        .font(Theme.body)
        .onReceive(NotificationCenter.default.publisher(for: .mynahShowPage)) { note in
            guard let request = note.object as? PageRequest else { return }
            page = request.page
            if request.page == .meetings { meeting = request.meeting }
        }
    }

    @ViewBuilder private var pageView: some View {
        switch page {
        case .home: HomePage(controller: controller, settings: settings, engine: engine, history: history, page: $page)
        case .history: HistoryPage(history: history)
        case .meetings:
            if let meetings = controller.meetings {
                MeetingsPage(meetings: meetings, settings: settings, focus: $meeting, page: $page)
            } else {
                MeetingsUnavailable()
            }
        case .todos:
            if let meetings = controller.meetings {
                ToDosPage(meetings: meetings) { focus in
                    meeting = focus
                    page = .meetings
                }
            } else {
                MeetingsUnavailable()
            }
        case .dictionary: DictionaryPage(settings: settings)
        case .snippets: SnippetsPage(settings: settings)
        case .settings: SettingsPage(controller: controller, settings: settings, engine: engine)
        case .about: AboutPage(updater: controller.updater)
        }
    }
}

private struct MeetingsUnavailable: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Meetings")
            Card {
                EmptyHint(symbol: "exclamationmark.triangle",
                          text: "Mynah couldn't open its meetings database. Check the engine log and restart the app.")
            }
        }
    }
}

extension Notification.Name {
    static let mynahShowPage = Notification.Name("mynah.showPage")
}

// MARK: - Sidebar

private struct Sidebar: View {
    var page: Page
    let meetings: MeetingController?
    let select: (Page) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                MynahMark(size: 21)
                Text("Mynah").font(Theme.editorial(24)).foregroundStyle(Theme.ink)
            }
            .padding(.leading, 22)
            .padding(.top, 43)
            .padding(.bottom, 18)

            ForEach(Page.allCases) { item in
                if item == .dictionary {
                    RowDivider().padding(.horizontal, 22).padding(.vertical, 10)
                }
                if item == .settings {
                    Spacer(minLength: 8)
                    SoundLines().frame(maxHeight: 76).padding(.bottom, 16)
                }
                SidebarItem(page: item, selected: page == item, meetings: item == .meetings ? meetings : nil) { select(item) }
                    .padding(.horizontal, 12)
            }
        }
        .padding(.bottom, 16)
        .frame(width: Theme.sidebarWidth)
        .background(Theme.sidebar)
    }
}

private struct SidebarItem: View {
    var page: Page
    var selected: Bool
    var meetings: MeetingController?
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: page.symbol)
                    .font(Theme.font(14))
                    .frame(width: 20)
                Text(page.title)
                    .font(Theme.font(13, selected ? .semibold : .regular))
                Spacer()
                if let meetings { SidebarLive(meetings: meetings) }
            }
            .foregroundStyle(selected ? Theme.accent : (hover ? Theme.ink : Theme.inkSecondary))
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .fill(selected ? Theme.selection : (hover ? Theme.border.opacity(0.35) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// A red dot next to "Meetings" while a call is being recorded.
private struct SidebarLive: View {
    @ObservedObject var meetings: MeetingController

    var body: some View {
        if meetings.isRecording { LiveDot(color: Theme.danger) }
    }
}

struct EngineStatusBadge: View {
    @ObservedObject var engine: EngineClient

    var body: some View {
        let (kind, text): (StatusBadge.Kind, String) = {
            switch engine.status {
            case .ready: return (.ok, "Engine ready")
            case .failed: return (.warn, "Engine error")
            case .stopped: return (.off, "Engine stopped")
            case .downloading: return (.busy, "Downloading models")
            case .settingUp: return (.busy, "Installing engine")
            case .starting, .loading: return (.busy, "Starting engine")
            }
        }()
        StatusBadge(kind: kind, text: text)
    }
}

// MARK: - Home

private struct HomePage: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: EngineClient
    @ObservedObject var history: HistoryStore
    @Binding var page: Page

    var body: some View {
        let today = Date.now
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("\(today.formatted(.dateTime.weekday(.wide))), \(today.formatted(.dateTime.month(.wide).day()))")
                        .font(Theme.title).foregroundStyle(Theme.ink)
                    Spacer()
                    EngineStatusBadge(engine: engine)
                }
                Text(status).font(Theme.body).foregroundStyle(Theme.inkSecondary)
            }

            if !controller.microphoneOK || !controller.accessibilityOK {
                PermissionsBanner(controller: controller)
            }

            figures
            DictationGuide(controller: controller, settings: settings)
            recentDictations
        }
    }

    private var figures: some View {
        HStack(spacing: 0) {
            figure("Words today", history.stats.wordsToday.formatted(), primary: true)
            figure("This week", history.stats.wordsThisWeek.formatted())
            figure("All time", history.stats.words.formatted())
            figure("Avg. turnaround", latency)
        }
        .padding(.vertical, 16)
        .homeSurface()
    }

    private func figure(_ label: String, _ value: String, primary: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(primary ? Theme.editorial(40).monospacedDigit() : Theme.stat)
                .foregroundStyle(primary ? Theme.accent : Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.65)
                .padding(.bottom, primary ? 0 : 3)
                .frame(height: 46, alignment: .bottom)
            Text(label).font(Theme.caption).foregroundStyle(Theme.inkSecondary)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            if !primary { Rectangle().fill(Theme.border).frame(width: 1, height: 52) }
        }
    }

    private var recentDictations: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Recent dictations").font(Theme.editorial(21)).foregroundStyle(Theme.ink)
                    if !history.recent.isEmpty {
                        Text("Click a transcript to copy it.").font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                    }
                }
                Spacer()
                if !history.recent.isEmpty {
                    Button("See all history") { page = .history }.buttonStyle(.quiet)
                }
            }
            if history.recent.isEmpty {
                EmptyHint(symbol: "waveform", text: "Nothing yet. Put your cursor in any text field, hold \(hotkeyName) and say something.")
                    .padding(18).homeSurface()
            } else {
                ForEach(history.recent.prefix(5)) { entry in
                    TranscriptRow(entry: entry, compact: true)
                        .homeSurface()
                }
            }
        }
    }

    private var hotkeyName: String { settings.data.hotkey.label }

    private var latency: String {
        let ms = history.stats.averageLatencyMs
        return ms == 0 ? "—" : String(format: "%.1f s", Double(ms) / 1000)
    }

    private var status: String {
        switch engine.status {
        case .ready: return "Text appears wherever your cursor is, and nothing leaves this Mac."
        case .stopped: return "You can dictate as soon as the engine is ready."
        case .failed: return "The engine isn't running. Open Settings to restart it or check the log."
        default: return engine.status.sentence + " You can dictate as soon as it's ready."
        }
    }
}

private extension View {
    func homeSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        return frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.border))
    }
}

/// Keep the live level meter with the shortcuts that start a recording.
private struct DictationGuide: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: SettingsStore

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Shortcuts").font(Theme.editorial(19))
                LiveWaveform(controller: controller, model: controller.overlay.model)
            }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity)
            .background(Theme.accentSoft)

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 18) {
                GridRow {
                    hotkey
                    Text("Hold to dictate")
                    Spacer(minLength: 12)
                    HStack(spacing: 4) {
                        KeyCap(label: "⌃", size: 12)
                        hotkey
                    }
                    .gridColumnAlignment(.trailing)
                    Text("Rewrite selection")
                }
                GridRow {
                    hotkey
                    Text("Tap for hands-free").help("Tap to start or stop hands-free dictation.")
                    Spacer(minLength: 12)
                    KeyCap(label: "esc", size: 12)
                    Text("Cancel")
                }
            }
            .font(Theme.body)
            .frame(maxWidth: 432)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .foregroundStyle(Theme.ink)
        .homeSurface()
    }

    private var hotkey: some View { HotkeyCap(choice: settings.data.hotkey, size: 12) }
}

/// Mirrors the overlay's bars while recording; rests as a quiet baseline otherwise.
private struct LiveWaveform: View {
    @ObservedObject var controller: AppController
    @ObservedObject var model: OverlayModel

    private static let rest: [Float] = (0..<OverlayModel.barCount).map { i in
        let t = Float(i) / Float(OverlayModel.barCount - 1)
        return 0.08 + 0.22 * sinf(t * .pi)
    }

    var body: some View {
        let recording: Bool = { if case .recording = controller.phase { return true } else { return false } }()
        let command: Bool = { if case .recording(true, _) = controller.phase { return true } else { return false } }()
        Waveform(levels: recording ? model.levels : Self.rest,
                 tint: recording ? (command ? Theme.liveInk : Theme.ink) : Theme.accent.opacity(0.6),
                 barWidth: 2.5, spacing: 2.5, minHeight: 3, maxHeight: 20)
            .frame(height: 22)
            .animation(.easeOut(duration: 0.2), value: recording)
            .accessibilityHidden(true)
    }
}

/// Draws the configured hotkey as a key cap, with the globe glyph for Fn.
struct HotkeyCap: View {
    var choice: HotkeyChoice
    var size: CGFloat = 15
    var tint: Color = Theme.ink

    var body: some View {
        switch choice {
        case .fn: KeyCap(label: "fn", symbol: "globe", size: size, tint: tint)
        case .rightOption: KeyCap(label: "⌥", size: size, tint: tint)
        case .rightCommand: KeyCap(label: "⌘", size: size, tint: tint)
        }
    }
}

private struct PermissionsBanner: View {
    @ObservedObject var controller: AppController

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.liveInk)
            VStack(alignment: .leading, spacing: 4) {
                Text("Mynah needs permission to work").font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                Text(missing).font(Theme.caption).foregroundStyle(Theme.inkSecondary)
            }
            Spacer()
            Button("Set up") { controller.showOnboarding() }.buttonStyle(.accent)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.liveSoft))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.live.opacity(0.45)))
    }

    private var missing: String {
        switch (controller.microphoneOK, controller.accessibilityOK) {
        case (false, false): return "Allow Microphone and Accessibility access to dictate into other apps."
        case (false, true): return "Allow Microphone access so Mynah can hear you."
        default: return "Allow Accessibility access for the hotkey and to type into other apps."
        }
    }
}

struct EmptyHint: View {
    var symbol: String
    var text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(Theme.font(18, .medium)).foregroundStyle(Theme.inkTertiary)
            Text(text).font(Theme.body).foregroundStyle(Theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
    }
}

// MARK: - History

struct TranscriptRow: View {
    var entry: HistoryEntry
    var compact = false
    @State private var copied = false
    @State private var hover = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(entry.text, forType: .string)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        if entry.kind == "command" {
                            Text("Edit").font(Theme.font(10, .semibold))
                                .foregroundStyle(Theme.liveInk)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous).fill(Theme.liveSoft))
                        }
                        Text(entry.app).foregroundStyle(Theme.inkSecondary)
                        if compact {
                            Text(Self.when(entry.date)).foregroundStyle(Theme.inkTertiary)
                        } else {
                            Text(entry.date, style: .time).foregroundStyle(Theme.inkTertiary)
                            let count = entry.wordCount
                            Text(count == 1 ? "1 word" : "\(count.formatted()) words")
                                .foregroundStyle(Theme.inkTertiary).padding(.leading, 6)
                        }
                    }
                    .font(Theme.caption)
                    Text(entry.text)
                        .font(Theme.body).foregroundStyle(Theme.ink)
                        .lineSpacing(3).lineLimit(compact ? 2 : nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Text(copied ? "Copied" : "Copy")
                    .font(Theme.font(11.5, .medium))
                    .foregroundStyle(copied ? Theme.ok : Theme.accent)
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .padding(.vertical, 15)
            .padding(.horizontal, 18)
            .frame(minHeight: compact ? 86 : nil)
            .background(hover ? Theme.accentSoft : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }

    private static func when(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: date, relativeTo: Date())
    }
}

private struct HistoryPage: View {
    @ObservedObject var history: HistoryStore
    @State private var confirmClear = false

    private func dayHeading(_ date: Date) -> String {
        let day = "\(date.formatted(.dateTime.weekday(.wide))), \(date.formatted(.dateTime.month(.wide).day()))"
        return Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? day : "\(day), \(date.formatted(.dateTime.year()))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top) {
                PageHeader(title: "History", subtitle: "Your dictations stay on this Mac. Click one to copy it.")
                Spacer()
                if !history.recent.isEmpty {
                    Button("Clear history") { confirmClear = true }.buttonStyle(.quiet).padding(.top, 4)
                        .confirmationDialog("Delete all dictation history?", isPresented: $confirmClear) {
                            Button("Delete", role: .destructive) { history.clear() }
                        } message: {
                            Text("This can't be undone.")
                        }
                }
            }
            if history.recent.isEmpty {
                EmptyHint(symbol: "clock", text: "Transcripts show up here after you dictate.")
                    .padding(18).homeSurface()
            } else {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(history.recent.enumerated()), id: \.element.id) { index, entry in
                        if index == 0 || !Calendar.current.isDate(entry.date, inSameDayAs: history.recent[index - 1].date) {
                            Text(dayHeading(entry.date))
                                .font(Theme.editorial(21)).foregroundStyle(Theme.ink)
                                .padding(.top, index == 0 ? 0 : 8)
                        }
                        TranscriptRow(entry: entry).homeSurface()
                    }
                }
            }
        }
    }
}

// MARK: - Dictionary

private struct DictionaryPage: View {
    @ObservedObject var settings: SettingsStore
    @State private var draft = ""

    private var terms: [String] { settings.data.vocabulary.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Dictionary", subtitle: "Give Mynah the exact spelling of names, places and technical terms.")
            VStack(alignment: .leading, spacing: 14) {
                Text("Add a word").font(Theme.editorial(19)).foregroundStyle(Theme.ink)
                HStack(spacing: 12) {
                    TextField("Add a word", text: $draft,
                              prompt: Text("Enter a word or name, e.g. Kubernetes").foregroundStyle(Theme.inkTertiary))
                        .folioInput()
                        .onSubmit(add)
                    Button("Add", systemImage: "plus", action: add)
                        .buttonStyle(.accent).disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(20).homeSurface()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Saved words").font(Theme.editorial(21)).foregroundStyle(Theme.ink)
                    Spacer()
                    Text(terms.count == 1 ? "1 word" : "\(terms.count) words")
                        .font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                }
                if terms.isEmpty {
                    EmptyHint(symbol: "character.book.closed", text: "Start with a name that Mynah often mishears.")
                        .padding(18).homeSurface()
                } else {
                    let groups = Dictionary(grouping: terms) { $0.prefix(1).uppercased() }
                    let letters = groups.keys.sorted()
                    VStack(spacing: 0) {
                        ForEach(letters, id: \.self) { letter in
                            HStack(spacing: 0) {
                                Text(letter).font(Theme.stat).foregroundStyle(Theme.accent)
                                    .frame(width: 68).frame(maxHeight: .infinity)
                                    .background(Theme.accentSoft)
                                FlowLayout(spacing: 10) {
                                    ForEach(groups[letter] ?? [], id: \.self) { term in
                                        Chip(text: term) { settings.data.vocabulary.removeAll { $0 == term } }
                                    }
                                }
                                .padding(.horizontal, 18).padding(.vertical, 16)
                            }
                            if letter != letters.last { RowDivider() }
                        }
                    }
                    .homeSurface()
                }
            }
        }
    }

    private func add() {
        let word = draft.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { return }
        if !settings.data.vocabulary.contains(word) { settings.data.vocabulary.append(word) }
        draft = ""
    }
}

private struct Chip: View {
    var text: String
    var remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 6) {
            Text(text).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
            Button(action: remove) {
                Image(systemName: "xmark").font(Theme.font(9, .bold))
                    .foregroundStyle(hover ? Theme.ink : Theme.inkTertiary)
                    .frame(width: 22, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(text)")
            .help("Remove \(text)")
        }
        .padding(.leading, 11).padding(.trailing, 3)
        .background(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous).fill(Theme.well))
        .overlay(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous).strokeBorder(hover ? Theme.borderStrong : Theme.border))
        .onHover { hover = $0 }
    }
}

extension View {
    func folioInput() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        return textFieldStyle(.plain).font(Theme.body).foregroundStyle(Theme.ink)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Theme.well, in: shape)
            .overlay(shape.strokeBorder(Theme.border))
    }
}

/// Wraps children onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width == .infinity ? x : width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Snippets

private struct SnippetsPage: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top) {
                PageHeader(title: "Snippets", subtitle: "Say a short phrase and Mynah inserts the full text.")
                Spacer()
                Button("New snippet") { settings.data.snippets.insert(Snippet(trigger: "", text: ""), at: 0) }
                    .buttonStyle(.accent).padding(.top, 4)
            }
            if settings.data.snippets.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("When I say").font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                            Text("“My calendar link”").font(Theme.editorial(21)).foregroundStyle(Theme.ink)
                        }
                        .fixedSize()
                        SoundLines().frame(height: 52)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Insert").font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                            Text(verbatim: "https://cal.com/you").font(Theme.editorial(21)).foregroundStyle(Theme.accent)
                        }
                        .fixedSize()
                    }
                    .padding(.horizontal, 20).padding(.vertical, 24).background(Theme.accentSoft)
                    Text("Create your first snippet for a link, address or reply you use often.")
                        .font(Theme.body).foregroundStyle(Theme.inkSecondary).padding(20)
                }
                .homeSurface()
            } else {
                VStack(spacing: 16) {
                    ForEach($settings.data.snippets) { $snippet in
                        SnippetCard(snippet: $snippet) {
                            settings.data.snippets.removeAll { $0.id == snippet.id }
                        }
                    }
                }
            }
        }
    }
}

private struct SnippetCard: View {
    @Binding var snippet: Snippet
    var remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("When I say").font(Theme.heading)
                TextField("my calendar link", text: $snippet.trigger)
                    .folioInput().accessibilityLabel("When I say")
            }
            .frame(width: 190)
            Image(systemName: "arrow.right").foregroundStyle(Theme.accent)
                .frame(height: 34).padding(.top, 24)
            VStack(alignment: .leading, spacing: 8) {
                Text("Insert").font(Theme.heading)
                TextField("https://cal.com/you", text: $snippet.text, axis: .vertical)
                    .lineLimit(1...4)
                    .folioInput().accessibilityLabel("Insert")
            }
            Button(action: remove) {
                Image(systemName: "trash").font(Theme.font(13))
                    .foregroundStyle(hover ? Theme.danger : Theme.inkTertiary)
                    .frame(width: 28, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete snippet")
            .accessibilityLabel("Delete snippet")
            .onHover { hover = $0 }
            .padding(.top, 24)
        }
        .foregroundStyle(Theme.ink)
        .padding(20).homeSurface()
    }
}

// MARK: - Settings

/// A group of related preferences, shared by all four Settings tabs.
struct PreferenceGroup<Content: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(Theme.editorial(19)).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.top, 4)
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 4)
        .homeSurface()
    }
}

struct PreferenceRow<Control: View>: View {
    var title: String
    var detail: String?
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(Theme.heading).foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail).font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control().fixedSize()
        }
        .padding(.vertical, 14)
    }
}

private struct SettingsPage: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: EngineClient
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var microphones = AudioDevices.inputs()
    @State private var models: ModelsResponse?
    @State private var loadError: String?
    @State private var section = "Dictation"

    private var selectedMicConnected: Bool { microphones.contains { $0.uid == settings.data.inputDevice } }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    PageHeader(title: "Settings")
                    Spacer()
                    EngineStatusBadge(engine: engine)
                }
                FolioTabs(labels: ["Dictation", "Meetings", "Models", "System"], selection: $section)
            }
            switch section {
            case "Dictation":
                dictationSettings
            case "Meetings":
                MeetingsSettingsCard(settings: settings, engine: engine, meetings: controller.meetings)
            case "Models":
                modelSettings
            default:
                systemSettings
            }
        }
    }

    @ViewBuilder private var dictationSettings: some View {
        PreferenceGroup(title: "Recording") {
            PreferenceRow(title: "Hotkey", detail: hotkeyDetail) {
                PickerField(selection: $settings.data.hotkey) {
                    ForEach(HotkeyChoice.allCases) { Text($0.label).tag($0) }
                }
                .frame(width: 210).accessibilityLabel("Hotkey")
            }
            RowDivider()
            PreferenceRow(title: "Microphone", detail: micDetail) {
                PickerField(selection: $settings.data.inputDevice) {
                    if settings.data.inputDevice.isEmpty { Text("System default").tag("") }
                    ForEach(microphones) { Text($0.name).tag($0.uid) }
                    if !settings.data.inputDevice.isEmpty, !selectedMicConnected {
                        Text("Disconnected device").tag(settings.data.inputDevice)
                    }
                }
                .frame(width: 210).accessibilityLabel("Microphone")
                .onAppear { microphones = AudioDevices.inputs() }
            }
            RowDivider()
            PreferenceRow(title: "Sounds", detail: "A soft tick when recording starts and stops.") {
                Toggle("", isOn: $settings.data.playSounds).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Sounds")
            }
            RowDivider()
            PreferenceRow(title: "Pause media while dictating", detail: "Resume music and videos when you stop dictating.") {
                Toggle("", isOn: $settings.data.pauseMedia).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Pause media while dictating")
            }
        }

        PreferenceGroup(title: "Text and clipboard") {
            PreferenceRow(title: "AI cleanup", detail: "Remove filler, fix punctuation, apply spoken corrections.") {
                Toggle("", isOn: $settings.data.cleanupEnabled).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("AI cleanup")
            }
            RowDivider()
            PreferenceRow(title: "Restore clipboard", detail: "Put whatever you had copied back after pasting.") {
                Toggle("", isOn: $settings.data.restoreClipboard).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Restore clipboard")
            }
        }

        TypedAppsCard(settings: settings)
    }

    @ViewBuilder private var modelSettings: some View {
        PreferenceGroup(title: "Engine") {
            PreferenceRow(title: "Local engine", detail: loadedDetail) {
                Button("Restart") { controller.startEngine() }.buttonStyle(.quiet)
            }
            RowDivider()
            PreferenceRow(title: "Engine log", detail: "Include the log when reporting a problem.") {
                Button("Open log") { NSWorkspace.shared.open(EngineClient.logFile) }.buttonStyle(.quiet)
            }
        }

        PreferenceGroup(title: "Models", subtitle: "Models marked ↓ download on first use (a few GB). Changes apply automatically.") {
            if let models {
                PreferenceRow(title: "Speech recognition") {
                    modelPicker(selection: $settings.data.asrModel, options: models.asr, allowNone: false)
                        .accessibilityLabel("Speech recognition")
                }
                RowDivider()
                PreferenceRow(title: "Cleanup model") {
                    modelPicker(selection: $settings.data.llmModel, options: models.llm, allowNone: true)
                        .accessibilityLabel("Cleanup model")
                }
                RowDivider()
                PreferenceRow(title: "Command-mode model", detail: "Rewrites selected text when you hold Control too.") {
                    modelPicker(selection: $settings.data.commandModel,
                                options: models.llm.filter { $0.can_command == true }, allowNone: true)
                        .accessibilityLabel("Command-mode model")
                }
            } else {
                Text(loadError ?? "The model list appears once the engine is running.")
                    .font(Theme.body).foregroundStyle(Theme.inkSecondary).padding(.vertical, 14)
            }
        }
        .task(id: engine.status) { await refreshModels() }
    }

    @ViewBuilder private var systemSettings: some View {
        PreferenceGroup(title: "General") {
            PreferenceRow(title: "Appearance") {
                PickerField(selection: $settings.data.appearance) {
                    ForEach(AppearanceChoice.allCases) { Text($0.label).tag($0) }
                }
                .frame(width: 210).accessibilityLabel("Appearance")
            }
            RowDivider()
            PreferenceRow(title: "Launch at login") {
                Toggle("", isOn: $launchAtLogin).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Launch at login")
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
        }

        UpdatesCard(updater: controller.updater)

        PreferenceGroup(title: "Permissions") {
            permissionRow("Microphone", granted: controller.microphoneOK, detail: "To hear you.", pane: "Privacy_Microphone")
            RowDivider()
            permissionRow("Accessibility", granted: controller.accessibilityOK,
                          detail: "For the global hotkey, reading the focused app, and pasting or typing text.",
                          pane: "Privacy_Accessibility")
        }
    }

    private var hotkeyDetail: String {
        var text = "Hold to talk or tap for hands-free. Hold with Control to edit selected text. Press Esc to cancel."
        if settings.data.hotkey == .fn {
            text += " In System Settings › Keyboard, set the Globe key to “Do Nothing” to keep the emoji picker closed."
        }
        return text
    }

    private var micDetail: String {
        if !settings.data.inputDevice.isEmpty, !selectedMicConnected {
            return "That microphone isn't connected. Mynah uses the built-in mic until it's back."
        }
        return "Using a Bluetooth headset’s mic lowers playback to call quality."
    }

    private var loadedDetail: String? {
        guard let health = engine.health else { return nil }
        let names = [health.asr, health.llm, health.command_llm].compactMap { $0 }
        return names.isEmpty ? nil : "Loaded: " + names.joined(separator: ", ")
    }

    private func refreshModels() async {
        do { models = try await engine.models() } catch { loadError = error.localizedDescription }
    }

    private func modelPicker(selection: Binding<String>, options: [ModelInfo], allowNone: Bool) -> some View {
        PickerField(selection: selection) {
            if allowNone { Text("None").tag("none") }
            ForEach(options) { m in
                Text("\(m.key) (\(m.params))\(m.downloaded ? "" : "  ↓")").tag(m.key)
            }
        }
        .frame(width: 240)
    }

    private func permissionRow(_ name: String, granted: Bool, detail: String, pane: String) -> some View {
        PreferenceRow(title: name, detail: detail) {
            if granted {
                StatusBadge(kind: .ok, text: "Allowed")
            } else {
                HStack(spacing: 10) {
                    StatusBadge(kind: .warn, text: "Not allowed")
                    Button("Open System Settings") { Permissions.openSettings(pane) }.buttonStyle(.accent)
                }
            }
        }
    }
}

private struct TypedAppsCard: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        PreferenceGroup(title: "Type instead of paste") {
            PreferenceRow(title: "App exceptions", detail: "For remote desktops and virtual machines that block pasting, Mynah can type each key instead. This is slower, and some emoji or special characters may be lost.") {
                Button("Add app…") { chooseApp() }.buttonStyle(.quiet)
            }
            if !settings.data.typedApps.isEmpty {
                FlowLayout(spacing: 10) {
                    ForEach(settings.data.typedApps) { app in
                        Chip(text: app.name) { settings.data.typedApps.removeAll { $0.bundleID == app.bundleID } }
                    }
                }
                .padding(.bottom, 16)
            }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier,
              !settings.data.typedApps.contains(where: { $0.bundleID == bundleID }) else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        settings.data.typedApps.append(TypedApp(bundleID: bundleID, name: name))
    }
}

private struct UpdatesCard: View {
    @ObservedObject var updater: Updater

    var body: some View {
        PreferenceGroup(title: "Updates") {
            PreferenceRow(title: "Version \(Updater.currentVersion)") {
                Button("Check now") { updater.checkForUpdates() }.buttonStyle(.quiet).disabled(!updater.canCheck)
            }
            RowDivider()
            PreferenceRow(title: "Check automatically", detail: "Once a day. Mynah asks before installing.") {
                Toggle("", isOn: $updater.automaticallyChecks).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Check automatically")
            }
            RowDivider()
            PreferenceRow(title: "Install automatically", detail: "Download updates in the background and install them when Mynah quits.") {
                Toggle("", isOn: $updater.automaticallyInstalls).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Install automatically")
            }
            RowDivider()
            PreferenceRow(title: "Beta versions", detail: "Get pre-releases with new features before they're stable.") {
                Toggle("", isOn: $updater.includeBetas).labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Beta versions")
            }
        }
        .disabled(!Updater.available)
    }
}

// MARK: - About

private struct AboutPage: View {
    @ObservedObject var updater: Updater
    private var version: String { Updater.currentVersion }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        SoundLines().scaleEffect(x: -1, y: 1)
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable().frame(width: 100, height: 100)
                            .accessibilityHidden(true)
                        SoundLines()
                    }
                    .frame(height: 78).padding(.vertical, 10)
                    Text("Mynah").font(Theme.title).foregroundStyle(Theme.ink)
                    Text("Version \(version)").font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                }
                VStack(spacing: 10) {
                    Text("Mynah transcribes and cleans up dictation with MLX on Apple silicon. Nothing you say leaves this Mac.")
                        .font(Theme.body).foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(3).frame(maxWidth: 440)
                    Text("Named after the mynah bird, known for imitating human speech.")
                        .font(Theme.caption).foregroundStyle(Theme.inkTertiary)
                }
                HStack(spacing: 12) {
                    Button("GitHub") { NSWorkspace.shared.open(AppController.repoURL) }.buttonStyle(.quiet)
                    Button("Check for updates") { updater.checkForUpdates() }.buttonStyle(.quiet).disabled(!updater.canCheck)
                    Button("Report an issue") { NSWorkspace.shared.open(AppController.repoURL.appendingPathComponent("issues")) }.buttonStyle(.quiet)
                }
            }
            .multilineTextAlignment(.center).padding(.vertical, 26).homeSurface()

            VStack(alignment: .leading, spacing: 10) {
                Text("Models and licenses").font(Theme.editorial(19)).foregroundStyle(Theme.ink)
                Text("Mynah is available under the MIT license. Models downloaded from Hugging Face have separate licenses, including CC BY 4.0 for NVIDIA Parakeet and the Gemma Terms of Use for Google Gemma. See the README for other models.")
                    .font(Theme.body).foregroundStyle(Theme.inkSecondary).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20).homeSurface()
        }
    }
}
