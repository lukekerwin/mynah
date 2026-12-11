import MynahCore
import SwiftUI

/// Recording, transcript and storage preferences in Settings.
struct MeetingsSettingsCard: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: EngineClient
    let meetings: MeetingController?
    @State private var showSetup = false
    @State private var showPeople = false
    @State private var llms: [ModelInfo] = []

    private var m: Binding<MeetingSettings> { $settings.data.meetings }
    private var enabled: Bool { settings.data.meetings.enabled }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PreferenceGroup(title: "Meeting capture",
                            subtitle: "Mynah detects Microsoft Teams calls and records your mic and the call on separate tracks. Start recording other apps from the menu bar. Audio, transcripts, notes and to-dos stay on this Mac.") {
                PreferenceRow(title: "Record and transcribe calls", detail: unsupported) {
                    Toggle("", isOn: Binding(
                        get: { enabled },
                        set: { on in
                            if on, !settings.data.meetings.consentAcknowledged { showSetup = true } else { m.wrappedValue.enabled = on }
                        }))
                    .labelsHidden().toggleStyle(AccentToggleStyle())
                    .accessibilityLabel("Record and transcribe calls")
                    .disabled(!MeetingController.isSupported || meetings == nil)
                }
                if enabled {
                    RowDivider()
                    PreferenceRow(title: "When a Teams call starts") {
                        PickerField(selection: m.autoRecord) {
                            Text("Record automatically").tag(true)
                            Text("Ask me first").tag(false)
                        }
                        .frame(width: 210).accessibilityLabel("When a Teams call starts")
                    }
                    if let meetings {
                        RowDivider()
                        SystemAudioRow(meetings: meetings)
                    }
                }
            }

            if enabled {
                PreferenceGroup(title: "During calls") {
                    PreferenceRow(title: "Live transcript",
                                  detail: "Hover over the indicator at the right edge of the screen to read along.") {
                        Toggle("", isOn: m.liveTranscript).labelsHidden().toggleStyle(AccentToggleStyle())
                            .accessibilityLabel("Live transcript")
                    }
                    RowDivider()
                    PreferenceRow(title: "Pause my mic with ⌃⌥M", detail: "Everyone else keeps being transcribed.") {
                        Toggle("", isOn: m.pauseMicShortcut).labelsHidden().toggleStyle(AccentToggleStyle())
                            .accessibilityLabel("Pause my mic with ⌃⌥M")
                    }
                    RowDivider()
                    PreferenceRow(title: "Skip me while muted in Teams",
                                  detail: "Headphones give the cleanest transcript. On speakers, Mynah drops lines your mic picked up from the call.") {
                        Toggle("", isOn: m.teamsMuteDetection).labelsHidden().toggleStyle(AccentToggleStyle())
                            .accessibilityLabel("Skip me while muted in Teams")
                    }
                }

                PreferenceGroup(title: "Notes and recordings") {
                    PreferenceRow(title: "Recognize speakers",
                                  detail: "After each call, Mynah identifies voices you’ve named before. Voiceprints stay on this Mac.") {
                        HStack(spacing: 10) {
                            if meetings != nil {
                                Button("People…") { showPeople = true }.buttonStyle(.quiet)
                            }
                            Toggle("", isOn: m.recognizeSpeakers).labelsHidden().toggleStyle(AccentToggleStyle())
                                .accessibilityLabel("Recognize speakers")
                        }
                    }
                    RowDivider()
                    PreferenceRow(title: "Notes model") {
                        PickerField(selection: m.summaryModel) {
                            Text("Same as cleanup model").tag("default")
                            ForEach(llms) { model in
                                Text("\(model.key) (\(model.params))\(model.downloaded ? "" : "  ↓")").tag(model.key)
                            }
                        }
                        .frame(width: 210).accessibilityLabel("Notes model")
                    }
                    RowDivider()
                    PreferenceRow(title: "Your name", detail: "Helps the notes assign to-dos to you.") {
                        TextField("Optional", text: m.myName)
                            .folioInput().frame(width: 210).accessibilityLabel("Your name")
                    }
                    RowDivider()
                    PreferenceRow(title: "Keep meeting audio",
                                  detail: "Transcripts, notes and to-dos stay until you delete them. Audio is about 30 MB an hour.") {
                        PickerField(selection: m.audioRetention) {
                            ForEach(AudioRetention.allCases) { Text($0.label).tag($0) }
                        }
                        .frame(width: 210).accessibilityLabel("Keep meeting audio")
                    }
                }
            }
        }
        .sheet(isPresented: $showPeople) {
            if let meetings { PeopleSheet(store: meetings.store) { showPeople = false } }
        }
        .sheet(isPresented: $showSetup) {
            if let meetings {
                MeetingSetupView(settings: settings, meetings: meetings) { showSetup = false }
            }
        }
        .task(id: engine.status) {
            if let models = try? await engine.models() {
                llms = models.llm.filter { $0.can_command == true }  // general-purpose models only
            }
        }
    }

    private var unsupported: String? {
        MeetingController.isSupported ? nil : "Needs macOS 14.2 or later."
    }
}

private struct SystemAudioRow: View {
    @ObservedObject var meetings: MeetingController

    var body: some View {
        PreferenceRow(title: "System audio", detail: "Allows Mynah to hear other people on the call without capturing your screen.") {
            VStack(alignment: .trailing, spacing: 8) {
                if meetings.permissionProblem {
                    StatusBadge(kind: .warn, text: "Couldn't hear the last call")
                } else if meetings.systemAudioVerified {
                    StatusBadge(kind: .ok, text: "Allowed")
                } else {
                    StatusBadge(kind: .off, text: "Checked on your first call")
                }
                Button("Open System Settings") { Permissions.openSettings("Privacy_ScreenCapture") }.buttonStyle(.quiet)
            }
        }
    }
}

/// First-time setup when turning meeting capture on.
struct MeetingSetupView: View {
    @ObservedObject var settings: SettingsStore
    let meetings: MeetingController
    var done: () -> Void
    @State private var understood = false
    @State private var notificationsAsked = false
    @State private var audioAsked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up meeting capture").font(Theme.title).tracking(-0.3).foregroundStyle(Theme.ink)
                Text("Three things before Mynah records a call.").font(Theme.body).foregroundStyle(Theme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
            .overlay(alignment: .bottom) { RowDivider() }

            VStack(alignment: .leading, spacing: 10) {
                step(1, done: understood, title: "Recording calls",
                     detail: "Recording laws differ by place; in some, everyone on a call must agree. Unlike Teams' own recording, other participants are not told. Only record calls you're allowed to. Audio, transcripts and notes stay on this Mac.") {
                    Toggle("I understand", isOn: $understood).toggleStyle(AccentToggleStyle()).font(Theme.body).frame(width: 130)
                }
                step(2, done: notificationsAsked, title: "Notifications",
                     detail: "So Mynah can tell you when it starts recording and when the notes are ready.") {
                    Button("Allow") {
                        Task {
                            _ = await meetings.notifications.requestAuthorization()
                            notificationsAsked = true
                        }
                    }
                    .buttonStyle(.accent)
                }
                step(3, done: audioAsked, title: "System audio",
                     detail: "Lets Mynah hear the other people on the call, not your screen. macOS asks once.") {
                    Button("Allow") {
                        Task {
                            await meetings.requestSystemAudioPermission()
                            audioAsked = true
                        }
                    }
                    .buttonStyle(.accent)
                }
                HStack {
                    Text("A small voice-detection model (about 2 MB) downloads when you finish.")
                        .font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                    Spacer()
                    Button("Cancel") { done() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                    Button("Turn on") {
                        settings.data.meetings.consentAcknowledged = true
                        settings.data.meetings.enabled = true
                        done()
                    }
                    .buttonStyle(.accent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!understood)
                }
                .padding(.top, 8)
            }
            .padding(22)
        }
        .frame(width: 540)
        .background(Theme.canvas)
        .font(Theme.body)
    }

    private func step<Accessory: View>(_ number: Int, done: Bool, title: String, detail: String,
                                       @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous).fill(done ? Theme.accentFill : Theme.well)
                    .overlay(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous).strokeBorder(done ? Color.clear : Theme.borderStrong))
                if done {
                    Image(systemName: "checkmark").font(Theme.font(11, .bold)).foregroundStyle(Theme.onInk)
                } else {
                    Text("\(number)").font(Theme.display(12, weight: .bold)).foregroundStyle(Theme.inkSecondary)
                }
            }
            .frame(width: 24, height: 24)
            .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                Text(detail).font(Theme.caption).foregroundStyle(Theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.border))
        .animation(.easeOut(duration: 0.2), value: done)
    }
}

/// Everyone named from a meeting: rename them, or forget them and their voice.
private struct PeopleSheet: View {
    let store: MeetingStore
    var done: () -> Void
    @State private var people: [Person] = []
    @State private var counts: [String: Int] = [:]
    @State private var confirmForget = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("People").font(Theme.editorial(24)).foregroundStyle(Theme.ink)
                Text("Name a speaker on a meeting's page to add someone. Their voiceprints never leave this Mac.")
                    .font(Theme.caption).foregroundStyle(Theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Card(padding: 12) {
                if people.isEmpty {
                    EmptyHint(symbol: "person.2", text: "Nobody named yet.")
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(people.enumerated()), id: \.element.id) { index, p in
                                if index > 0 { RowDivider() }
                                PersonRow(person: p, meetings: counts[p.id] ?? 0,
                                          rename: { try? store.renamePerson(id: p.id, to: $0); reload() },
                                          delete: { try? store.deletePerson(id: p.id); reload() })
                            }
                        }
                    }
                    .frame(maxHeight: 320)
                }
            }
            HStack {
                Button("Forget all voices…") { confirmForget = true }.buttonStyle(.quiet).disabled(people.isEmpty)
                Spacer()
                Button("Done") { done() }.buttonStyle(.accent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 460)
        .background(Theme.canvas)
        .font(Theme.body)
        .onAppear(perform: reload)
        .confirmationDialog("Forget everyone's voice?", isPresented: $confirmForget) {
            Button("Forget all voices", role: .destructive) {
                try? store.forgetAllVoices()
                reload()
            }
        } message: {
            Text("Names and voiceprints are deleted. Transcripts keep “Speaker 1”, “Speaker 2” and so on.")
        }
    }

    private func reload() {
        people = (try? store.people()) ?? []
        counts = (try? store.meetingCounts()) ?? [:]
    }
}

private struct PersonRow: View {
    var person: Person
    var meetings: Int
    var rename: (String) -> Void
    var delete: () -> Void
    @State private var name = ""
    @State private var confirmForget = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(String(person.name.prefix(1)).uppercased())
                .font(Theme.font(12, .bold)).foregroundStyle(Theme.accent)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous).fill(Theme.accentSoft))
            VStack(alignment: .leading, spacing: 1) {
                TextField("Name", text: $name)
                    .textFieldStyle(.plain).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, f in if !f { commit() } }
                Text(meetings == 1 ? "Heard in 1 meeting" : "Heard in \(meetings) meetings")
                    .font(Theme.caption).foregroundStyle(Theme.inkSecondary)
            }
            Spacer()
            Button { confirmForget = true } label: {
                Image(systemName: "trash").font(Theme.font(12)).foregroundStyle(Theme.inkSecondary)
            }
            .buttonStyle(.plain)
            .help("Forget \(person.name) and their voice")
        }
        .padding(.vertical, 8)
        .onAppear { name = person.name }
        .confirmationDialog("Forget \(person.name)?", isPresented: $confirmForget) {
            Button("Forget \(person.name)", role: .destructive, action: delete)
        } message: {
            Text("Their name and voice are deleted. Meetings they were in show them as “Speaker 1”, “Speaker 2” and so on.")
        }
    }

    private func commit() {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { name = person.name } else if t != person.name { rename(t) }
    }
}
