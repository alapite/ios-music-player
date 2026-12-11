import SwiftUI

struct LibrarySleeve: View {
    let canShuffle: Bool
    let isShuffling: Bool
    let playableCount: Int?
    let shuffle: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let sleeveColor = Color(red: 0.16, green: 0.11, blue: 0.15)
    private let labelColor = Color(red: 1, green: 0.72, blue: 0.52)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MUSIC PLAYER")
                .font(.caption2.weight(.bold).monospaced())
                .tracking(3)
                .foregroundStyle(labelColor)
            Text("In rotation.")
                .font(.system(.largeTitle, design: .serif, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Group {
                if let playableCount {
                    Text("^[\(playableCount) playable song](inflect: true)")
                } else {
                    Text("Your music, in a new order.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.82))

            Button(action: shuffle) {
                if isShuffling {
                    HStack {
                        ProgressView()
                            .controlSize(.small)
                        Text("Starting playback…")
                    }
                } else if dynamicTypeSize.isAccessibilitySize {
                    Text("Smart Shuffle")
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Smart Shuffle", systemImage: "shuffle")
                }
            }
            .font(.headline)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(labelColor)
            .foregroundStyle(canShuffle ? Color.black : Color.white.opacity(0.72))
            .disabled(!canShuffle)
            .accessibilityIdentifier("library.shuffle")
            .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .trailing) {
                sleeveColor
                ZStack {
                    Circle().fill(.black.opacity(0.36))
                    ForEach(0..<9) { ring in
                        Circle()
                            .strokeBorder(labelColor.opacity(ring.isMultiple(of: 3) ? 0.27 : 0.15), lineWidth: 1)
                            .padding(CGFloat(ring * 10))
                    }
                    Circle()
                        .fill(labelColor.opacity(0.45))
                        .frame(width: 57, height: 57)
                    Circle()
                        .fill(sleeveColor)
                        .frame(width: 8, height: 8)
                }
                .frame(width: 224, height: 224)
                .offset(x: 79, y: -27)
            }
            .accessibilityHidden(true)
        }
        .clipShape(.rect(cornerRadius: 24))
    }
}
