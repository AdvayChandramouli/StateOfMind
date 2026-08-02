import SwiftUI

struct SettingsView: View {
    @ObservedObject var prefs: AppPreferences
    var onShowWalkthrough: (() -> Void)?
    var onDone: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var showSavedFeedback = false

    var body: some View {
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
                    LabeledContent("Hotkey", value: AppConfigSnapshot.hotkeyLabel)
                        .foregroundStyle(.secondary)
                }

                Section {
                    TextField(
                        "Whisper binary",
                        text: $prefs.whisperBin,
                        prompt: Text(whisperBinPrompt))
                    TextField(
                        "Whisper model",
                        text: $prefs.whisperModel,
                        prompt: Text(whisperModelPrompt))
                } header: {
                    Text("Speech-to-text")
                } footer: {
                    Text(
                        "Set STATEOFMIND_WHISPER_BIN / STATEOFMIND_WHISPER_MODEL as env vars to override saved values.")
                }

                Section {
                    TextField("Model", text: $prefs.ollamaModel, prompt: Text(prefs.resolvedOllamaModel))
                    TextField("URL", text: $prefs.ollamaURL, prompt: Text(prefs.resolvedOllamaURL))
                } header: {
                    Text("Ollama")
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
        }
        .padding(16)
        .frame(width: 360, height: 500)
    }

    // MARK: - Private

    private func finish() {
        if let onDone {
            onDone()
        } else {
            dismiss()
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
