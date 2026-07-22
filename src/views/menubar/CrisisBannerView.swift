import SwiftUI

struct CrisisBannerView: View {
    static let message = "If you're going through a tough time, support is available 24/7. Call or text 988 (US Crisis Helpline)."

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "heart.fill")
                .foregroundStyle(.red)
                .accessibilityHidden(true)

            Text(Self.message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}
