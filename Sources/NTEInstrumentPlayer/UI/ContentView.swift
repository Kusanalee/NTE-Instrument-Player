import AppKit
import NTEInstrumentPlayerCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var isDropTarget = false
    @State private var showingStatus = false
    @State private var dropError: String?
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack {
            NavigationStack {
                TabView(selection: Binding(
                    get: { viewModel.isGuitarSelected },
                    set: viewModel.selectGuitar
                )) {
                    playerBody(isGuitar: false)
                        .tabItem { Label("Piano", systemImage: "pianokeys") }
                        .tag(false)
                    playerBody(isGuitar: true)
                        .tabItem { Label(LayoutMode.akaneGuitar.displayName, systemImage: "guitars") }
                        .tag(true)
                }
                .padding(.top, 8)
                .navigationTitle(viewModel.document?.displayName ?? "NTE Instrument Player")
                .toolbar { toolbarContent }
            }

            if let remaining = viewModel.countdownRemaining {
                CountdownOverlayView(
                    remaining: remaining,
                    onCancel: viewModel.stop
                )
                .zIndex(1)
            }

            if isDropTarget {
                midiDropPrompt
                    .allowsHitTesting(false)
                    .zIndex(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget, perform: handleDrop)
        .alert("Couldn’t Open MIDI", isPresented: Binding(
            get: { dropError != nil },
            set: { if !$0 { dropError = nil } }
        )) {
            Button("OK", role: .cancel) { dropError = nil }
        } message: {
            Text(dropError ?? "")
        }
        .animation(.default, value: viewModel.countdownRemaining != nil)
        .sheet(isPresented: $viewModel.showingOnboarding) {
            OnboardingView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showingSheetExporter) {
            SheetExporterView(viewModel: viewModel)
                .frame(width: 760, height: 620)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            viewModel.refreshReadiness()
        }
        .preferredColorScheme(viewModel.settingsStore.settings.themePreference.colorScheme)
    }

    private var acceptedAppName: String {
        viewModel.settingsStore.settings.acceptedForegroundAppNames.first ?? "NTE"
    }

    private func playerBody(isGuitar: Bool) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                FileSummaryView(viewModel: viewModel)
                PlaybackModeView(viewModel: viewModel, isGuitar: isGuitar)
                ScrubberView(viewModel: viewModel)
                TrackListView(viewModel: viewModel)
                    .frame(minHeight: 260)

                if isGuitar || viewModel.settingsStore.settings.advancedSettingsEnabled {
                    KeyboardPreviewView(
                        settings: viewModel.settingsStore.settings,
                        layout: isGuitar ? .akaneGuitar : viewModel.settingsStore.settings.layoutMode
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: viewModel.openPanel) {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text("Open MIDI")
                }
                .fixedSize()
            }
            .accessibilityLabel("Open MIDI")
            .help("Open a .mid or .midi file")
        }

        ToolbarItemGroup(placement: .principal) {
            Button {
                if viewModel.playbackState == .playing || viewModel.playbackState == .countingDown {
                    viewModel.pause()
                } else {
                    viewModel.play()
                }
            } label: {
                Label(playbackButtonTitle, systemImage: playbackButtonTitle == "Pause" ? "pause.fill" : "play.fill")
            }
            .disabled(viewModel.document == nil || viewModel.isArranging)
            .help(playbackButtonTitle)

            Button(action: viewModel.stop) {
                Label("Stop", systemImage: "stop.fill")
            }
            .disabled(viewModel.playbackState == .idle || viewModel.playbackState == .stopped)

            Button(action: viewModel.toggleSpeakerPlayback) {
                Label("Listen", systemImage: "speaker.wave.2")
            }
            .disabled(viewModel.document == nil)
            .help("Listen to the original MIDI through your speakers")
        }

        ToolbarItem(placement: .primaryAction) {
            statusButton
        }

        if #available(macOS 26.0, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }

        ToolbarItem(placement: .primaryAction) {
            Button(action: { openSettings() }) {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings")
        }
    }

    private var playbackButtonTitle: String {
        switch viewModel.playbackState {
        case .playing, .countingDown: "Pause"
        case .paused: "Resume"
        default: "Play"
        }
    }

    private var midiDropPrompt: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "arrow.down.document")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("Drop your MIDI here")
                    .font(.title2.weight(.semibold))
                Text("One .mid or .midi file")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 28)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .shadow(color: .black.opacity(0.15), radius: 18, y: 5)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard providers.count == 1, let provider = providers.first else {
            dropError = "Drop one MIDI file at a time."
            return false
        }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, error in
            let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
            Task { @MainActor in
                guard error == nil, let url, url.isFileURL,
                      ["mid", "midi"].contains(url.pathExtension.lowercased()) else {
                    dropError = "Choose a file ending in .mid or .midi."
                    return
                }
                if !viewModel.load(url: url) {
                    dropError = viewModel.statusMessage
                }
            }
        }
        return true
    }

    private var statusButton: some View {
        Button {
            showingStatus.toggle()
        } label: {
            Image(systemName: showsSetupPrompt ? "exclamationmark.triangle.fill" : statusIcon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(showsSetupPrompt ? Color.orange : statusColor)
                .frame(width: 32, height: 32)
                .background(Color.primary.opacity(0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Program Status")
        .accessibilityValue(showsSetupPrompt ? "\(statusText), setup needed" : statusText)
        .help("Program Status")
        .popover(isPresented: $showingStatus, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Program Status")
                    .font(.headline)
                Label(statusText, systemImage: statusIcon)
                    .foregroundStyle(statusColor)
                Text(viewModel.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                if case let .blocked(step, detail) = viewModel.readiness {
                    Label(step.title, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Set Up…") {
                        showingStatus = false
                        viewModel.showingOnboarding = true
                    }
                } else {
                    Label("NTE playback setup complete", systemImage: "checkmark.circle")
                }
            }
            .padding(16)
            .frame(width: 300, alignment: .leading)
        }
    }

    private var showsSetupPrompt: Bool {
        !viewModel.readiness.isReady
            && (viewModel.playbackState == .idle || viewModel.playbackState == .stopped)
    }

    private var statusText: String {
        switch viewModel.playbackState {
        case .idle: viewModel.document == nil ? "No MIDI loaded" : "Ready"
        case .countingDown: "Get ready\u{2026}"
        case .playing:
            if let silence = viewModel.upcomingSilence {
                "Silent until \(viewModel.formatTime(silence.nextOnset)) \u{00b7} \(Int(silence.remaining))s"
            } else {
                "Playing"
            }
        case .paused: "Paused"
        case .stopped: "Stopped"
        case .completed: "Finished"
        case .lostFocus: "Lost focus on \(acceptedAppName)"
        }
    }

    private var statusIcon: String {
        switch viewModel.playbackState {
        case .idle: viewModel.document == nil ? "music.note" : "checkmark"
        case .countingDown: "timer"
        case .playing: viewModel.upcomingSilence != nil ? "hourglass" : "play.fill"
        case .paused: "pause.fill"
        case .stopped: "stop.fill"
        case .completed: "checkmark.circle.fill"
        case .lostFocus: "exclamationmark.triangle.fill"
        }
    }

    private var statusColor: Color {
        switch viewModel.playbackState {
        case .playing, .completed: .green
        case .lostFocus: .orange
        default: .secondary
        }
    }
}

extension ThemePreference {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private struct FileSummaryView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "music.note.list")
                    .font(.title2)
                VStack(alignment: .leading) {
                    Text(viewModel.document?.displayName ?? "No MIDI loaded")
                        .font(.headline)
                        .lineLimit(1)
                    Text(viewModel.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                if viewModel.isArranging {
                    ProgressView().controlSize(.small)
                }
            }

            HStack {
                Text("\(viewModel.mappedEvents.count) playable")
                Spacer()
                Text(viewModel.document.map { viewModel.formatTime($0.duration) } ?? "0:00")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.background.secondary.opacity(viewModel.settingsStore.settings.glassOpacity), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.secondary.opacity(0.18))
        }
    }
}

private struct PlaybackModeView: View {
    @ObservedObject var viewModel: AppViewModel
    let isGuitar: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Playback Mode", selection: $viewModel.isPreviewMode) {
                Text("Live").tag(false)
                Text("Preview").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(isPlaybackActive || viewModel.playbackState == .paused || viewModel.isArranging)
            .help("Preview arranges the MIDI without sending keys to NTE.")

            if isGuitar {
                Text("Press V in NTE to switch between Clean and Distorted. Try both tones with the same song.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Picker(
                    "Piano layout",
                    selection: Binding(
                        get: { viewModel.settingsStore.settings.layoutMode },
                        set: { viewModel.setLayoutMode($0) }
                    )
                ) {
                    ForEach(LayoutMode.pianoLayouts) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(isPlaybackActive)

                Text(modeDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !viewModel.readiness.isReady {
                HStack {
                    Label(
                        viewModel.readiness.blockingStep?.title ?? "Setup needed",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                    Spacer()
                    Button("Set Up\u{2026}") { viewModel.showingOnboarding = true }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .padding(12)
        .background(.background.secondary.opacity(viewModel.settingsStore.settings.glassOpacity), in: RoundedRectangle(cornerRadius: 8))
    }

    private var isPlaybackActive: Bool {
        viewModel.playbackState == .playing || viewModel.playbackState == .countingDown
    }

    private var modeDescription: String {
        switch viewModel.settingsStore.settings.layoutMode {
        case .nte36Chromatic:
            "Plays sharps and flats. Needs the Karabiner VirtualHID driver."
        case .nte21Natural, .akaneGuitar:
            "Needs keyboard access in \(AccessibilityPermission.settingsPaneName)."
        }
    }
}

private struct ScrubberView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(viewModel.formatTime(viewModel.progressTime))
                Slider(
                    value: Binding(
                        get: { viewModel.seekTime },
                        set: { viewModel.seek(to: $0) }
                    ),
                    in: 0...max(viewModel.duration, 0.01)
                )
                Text(viewModel.formatTime(viewModel.duration))
            }
            .font(.caption)

            ProgressView(value: viewModel.progressFraction)
                .progressViewStyle(.linear)
        }
        .padding(12)
        .background(.background.secondary.opacity(viewModel.settingsStore.settings.glassOpacity), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct PreviewLogView: View {
    let logText: String

    var body: some View {
        GroupBox {
            ScrollView {
                Text(logText.isEmpty ? "Preview events will appear here after playback." : logText)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(logText.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        } label: {
            Label("Preview Log", systemImage: "terminal")
        }
        .frame(minHeight: 110)
    }
}
