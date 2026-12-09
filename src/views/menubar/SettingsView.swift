import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var prefs: AppPreferences
    var onShowWalkthrough: (() -> Void)?
    var onDone: (() -> Void)?
    var exportJSON: (() throws -> Data)?
    var exportMarkdown: (() throws -> String)?
    var eraseJournal: (() throws -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var showSavedFeedback = false
    @State private var healthRows: [SetupHealthRow] = []
    @State private var isCheckingHealth = false
    @State private var pathsExpanded = false
    @State private var confirmErase = false
    @State private var settingsMessage: String?

    var body: some View {
        ZStack {
            LivingBackground(
                atmosphere: LivingAtmosphere.make(now: .now, averageSentiment: nil))
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Settings")
                        .font(.headline)
                    Spacer()
                    if showSavedFeedback {
                        Text("Saved")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .transition(.opacity)
                    }
                    Button("Done") {
                        withAnimation { showSavedFeedback = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            finish()
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                }
                .padding(.bottom, 12)

                Form {
                    Section {
                        if isCheckingHealth {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Checking…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        ForEach(healthRows, id: \.name) { row in
                            VStack(alignment: .leading, spacing: 2) {
                                LabeledContent(row.name, value: row.status.rawValue)
                                if !row.hint.isEmpty {
                                    Text(row.hint)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if shouldOfferSystemSettings(for: row) {
                                    Button("Open System Settings") {
                                        openSystemSettings(for: row)
                                    }
                                }
                            }
                        }
                        Button("Check") {
                            Task { await refreshHealth() }
                        }
                        .modifier(SettingsGlassButtonStyle())
                        .disabled(isCheckingHealth)
                    } header: {
                        Text("Setup")
                    }

                    Section {
                        LabeledContent("Hotkey", value: AppConfigSnapshot.hotkeyLabel)
                            .foregroundStyle(.secondary)
                    }

                    Section {
                        DisclosureGroup("Paths", isExpanded: $pathsExpanded) {
                            TextField(
                                "Whisper binary",
                                text: $prefs.whisperBin,
                                prompt: Text(whisperBinPrompt))
                            TextField(
                                "Whisper model",
                                text: $prefs.whisperModel,
                                prompt: Text(whisperModelPrompt))
                            TextField("Model", text: $prefs.ollamaModel, prompt: Text(prefs.resolvedOllamaModel))
                            TextField("URL", text: $prefs.ollamaURL, prompt: Text(prefs.resolvedOllamaURL))
                        }
                    } footer: {
                        Text(
                            "Set STATEOFMIND_WHISPER_BIN / STATEOFMIND_WHISPER_MODEL as env vars to override saved values.")
                    }

                    Section {
                        Button("Export JSON…") {
                            presentExport(isJSON: true)
                        }
                        .modifier(SettingsGlassButtonStyle())
                        .disabled(exportJSON == nil)
                        Button("Export Markdown…") {
                            presentExport(isJSON: false)
                        }
                        .modifier(SettingsGlassButtonStyle())
                        .disabled(exportMarkdown == nil)
                        Button("Erase Journal…", role: .destructive) {
                            confirmErase = true
                        }
                        .modifier(SettingsGlassButtonStyle())
                        .disabled(eraseJournal == nil)
                        if let settingsMessage {
                            Text(settingsMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("Journal")
                    }

                    Section {
                        Button("Show Walkthrough…") {
                            onShowWalkthrough?()
                        }
                        .accessibilityLabel("Show onboarding walkthrough")
                    } footer: {
                        Text("Drag the menubar icon toward the system status cluster; macOS remembers its position.")
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            }
            .padding(16)
        }
        .frame(width: 400, height: 680)
        .confirmationDialog(
            "Erase journal?",
            isPresented: $confirmErase,
            titleVisibility: .visible)
        {
            Button("Erase Journal", role: .destructive) {
                performErase()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes every entry and pending recording. Whisper, Ollama, and onboarding settings stay.")
        }
        .task {
            await refreshHealth()
        }
    }

    // MARK: - Private

    private func finish() {
        if let onDone {
            onDone()
        } else {
            dismiss()
        }
    }

    private func refreshHealth() async {
        isCheckingHealth = true
        healthRows = await SetupHealth.check(prefs: prefs)
        isCheckingHealth = false
    }

    private func shouldOfferSystemSettings(for row: SetupHealthRow) -> Bool {
        guard row.status == .missing || row.status == .error else { return false }
        return row.name == SetupHealth.microphoneName || row.name == SetupHealth.accessibilityName
    }

    private func openSystemSettings(for row: SetupHealthRow) {
        let urlString: String
        switch row.name {
        case SetupHealth.microphoneName:
            urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        case SetupHealth.accessibilityName:
            urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        default:
            return
        }
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    /// Writes only after the user picks a path. Cancel leaves the disk untouched.
    private func presentExport(isJSON: Bool) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if isJSON {
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "StateOfMind.json"
        } else {
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
            panel.nameFieldStringValue = "StateOfMind.md"
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            if isJSON {
                guard let exportJSON else { return }
                try exportJSON().write(to: url, options: .atomic)
            } else {
                guard let exportMarkdown else { return }
                try exportMarkdown().write(to: url, atomically: true, encoding: .utf8)
            }
            settingsMessage = "Exported"
        } catch {
            settingsMessage = "Export failed"
            NSLog("Journal export failed: %@", String(describing: error))
        }
    }

    private func performErase() {
        do {
            try eraseJournal?()
            settingsMessage = "Journal erased"
        } catch {
            settingsMessage = "Couldn't erase the journal"
            NSLog("Journal erase failed: %@", String(describing: error))
        }
    }

    private var whisperBinPrompt: String {
        let resolved = prefs.resolvedWhisperBin
        return resolved.isEmpty ? AppConfigSnapshot.whisperUnsetDisplay : resolved
    }

    private var whisperModelPrompt: String {
        let resolved = prefs.resolvedWhisperModel
        return resolved.isEmpty ? AppConfigSnapshot.whisperUnsetDisplay : resolved
    }
}

private struct SettingsGlassButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}
