import AppKit
import SwiftUI

// MARK: - Page model

private enum OnboardingPage: Int, CaseIterable {
    case welcome
    case permissions
    case howToJournal
    case done
}

// MARK: - OnboardingView

struct OnboardingView: View {
    var onComplete: () -> Void
    @State private var currentPage: OnboardingPage = .welcome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            pageContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 16) {
                pageIndicator
                navigationButtons
            }
            .padding(.bottom, 24)
        }
        .frame(width: 560, height: 420)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Page content

    @ViewBuilder
    private var pageContent: some View {
        switch currentPage {
        case .welcome:
            WelcomePage()
        case .permissions:
            PermissionsPage()
        case .howToJournal:
            HowToJournalPage()
        case .done:
            DonePage(onComplete: onComplete)
        }
    }

    // MARK: - Navigation

    private var isLastPage: Bool {
        currentPage == .done
    }

    private var navigationButtons: some View {
        HStack(spacing: 12) {
            if currentPage != .welcome {
                Button("Back") {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                        currentPage = OnboardingPage(rawValue: currentPage.rawValue - 1) ?? .welcome
                    }
                }
                .buttonStyle(.bordered)
            }

            Spacer()

            if !isLastPage {
                Button("Skip") {
                    onComplete()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            }

            if !isLastPage {
                Button("Next") {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                        currentPage = OnboardingPage(rawValue: currentPage.rawValue + 1) ?? .done
                    }
                }
                .modifier(OnboardingPrimaryButtonStyle())
            }
        }
        .padding(.horizontal, 32)
    }

    private var pageIndicator: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingPage.allCases, id: \.rawValue) { page in
                Circle()
                    .fill(page == currentPage ? CalmPalette.dotActive : CalmPalette.dotInactive)
                    .frame(width: 6, height: 6)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: currentPage)
            }
        }
    }
}

// MARK: - Welcome page

private struct WelcomePage: View {
    var body: some View {
        VStack(spacing: 20) {
            Image("AppLogo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("StateOfMind")
                    .font(.largeTitle.bold())

                Text("Local voice journaling. No cloud, no account.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.bottom, 60)
    }
}

// MARK: - Permissions page

private struct PermissionsPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Permissions needed")
                .font(.title2.bold())
                .padding(.horizontal, 32)
                .padding(.top, 32)

            VStack(alignment: .leading, spacing: 14) {
                PermissionRow(
                    icon: "mic.fill",
                    title: "Microphone",
                    description: "Required to record your voice.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                PermissionRow(
                    icon: "waveform",
                    title: "Speech Recognition",
                    description: "Used as the transcription fallback when Whisper is unavailable.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
                PermissionRow(
                    icon: "hand.raised.fill",
                    title: "Accessibility",
                    description: "Needed for global fn/Globe key detection.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
            }
            .padding(14)
            .glassCard(cornerRadius: 14)
            .padding(.horizontal, 32)

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PermissionRow: View {
    let icon: String
    let title: String
    let description: String
    let settingsURL: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Open") {
                if let url = URL(string: settingsURL) {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Open \(title) settings")
        }
    }
}

// MARK: - How to journal page

private struct HowToJournalPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("How to journal")
                .font(.title2.bold())
                .padding(.horizontal, 32)
                .padding(.top, 32)

            VStack(alignment: .leading, spacing: 16) {
                StepRow(number: "1", icon: "globe", text: "Hold fn (Globe) to start recording.")
                StepRow(
                    number: "2",
                    icon: "waveform",
                    text: "Speak naturally. A floating overlay shows your recording.")
                StepRow(
                    number: "3",
                    icon: "hand.raised",
                    text: "Release fn to stop. Your entry is transcribed and analysed locally.")
                StepRow(
                    number: "4",
                    icon: "brain.head.profile",
                    text: "The menubar feed updates with today's thoughts.")
            }
            .padding(14)
            .glassCard(cornerRadius: 14)
            .padding(.horizontal, 32)

            Spacer()

            Text("Your data lives at ~/Library/Application Support/StateOfMind/")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 32)
                .padding(.bottom, 60)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StepRow: View {
    let number: String
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(.tint.opacity(0.12))
                    .frame(width: 28, height: 28)
                Text(number)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
            }

            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Text(text)
                    .font(.callout)
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Done page

private struct DonePage: View {
    let onComplete: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.green)
                .symbolRenderingMode(.hierarchical)

            VStack(spacing: 8) {
                Text("You're set up")
                    .font(.largeTitle.bold())

                Text("Start journaling by holding fn in any app.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Get Started") {
                onComplete()
            }
            .modifier(OnboardingPrimaryButtonStyle())
            .controlSize(.large)
        }
        .padding(.bottom, 60)
    }
}

private struct OnboardingPrimaryButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}
