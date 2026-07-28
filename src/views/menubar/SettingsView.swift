import SwiftUI

struct SettingsView: View {
    let config: AppConfigSnapshot
    @Environment(\.dismiss) private var dismiss

    init(config: AppConfigSnapshot = AppConfigSnapshot()) {
        self.config = config
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Settings")
                    .font(.headline)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.bottom, 12)

            Form {
                Section {
                    LabeledContent("Hotkey", value: config.hotkeyLabel)
                }

                Section {
                    LabeledContent("Whisper binary", value: config.whisperBinDisplay)
                    LabeledContent("Whisper model", value: config.whisperModelDisplay)
                } header: {
                    Text("Speech-to-text")
                } footer: {
                    Text("Set STATEOFMIND_WHISPER_BIN and STATEOFMIND_WHISPER_MODEL to use whisper.cpp.")
                }

                Section {
                    LabeledContent("Model", value: config.ollamaModel)
                    LabeledContent("URL", value: config.ollamaURL)
                } header: {
                    Text("Ollama")
                } footer: {
                    Text("Editable preferences come later. Values shown are current defaults.")
                }
            }
            .formStyle(.grouped)
        }
        .padding(16)
        .frame(width: 360, height: 420)
    }
}
