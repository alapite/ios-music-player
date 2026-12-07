import SwiftUI

struct LibraryNotice: View {
    struct Action {
        let title: LocalizedStringKey
        let perform: () -> Void
    }

    let title: LocalizedStringKey
    let symbol: String
    let detail: Text
    var action: Action?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            detail
                .foregroundStyle(.secondary)
            if let action {
                Button(action: action.perform) {
                    Text(action.title)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}
