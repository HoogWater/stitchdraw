import SwiftUI

/// Row-by-row tracking while knitting/crocheting: shows the current row and
/// how many stitches of each color to work, in working order.
struct TrackingBar: View {
    @Binding var pattern: Pattern
    let onClose: () -> Void

    var body: some View {
        let y = pattern.trackingY
        let number = pattern.rowNumber(forY: y)
        let runs = pattern.rowRuns(y: y)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    pattern.moveTracking(by: -1)
                } label: {
                    Image(systemName: "chevron.backward.circle.fill").font(.title2)
                }
                .disabled(number <= 1)
                .hoverHelp("Vorige rij: ga één rij terug")

                VStack(alignment: .leading, spacing: 2) {
                    Text("Rij \(number) van \(pattern.height)")
                        .font(.headline)
                        .monospacedDigit()
                    Text(pattern.countsFromBottomRight ? "Lees van rechts naar links" : "Lees van links naar rechts")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button {
                    pattern.moveTracking(by: 1)
                } label: {
                    Image(systemName: "chevron.forward.circle.fill").font(.title2)
                }
                .disabled(number >= pattern.height)
                .hoverHelp("Volgende rij: ga naar de volgende rij als je deze af hebt")

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark.circle").font(.title3)
                }
                .hoverHelp("Volgmodus sluiten en verder tekenen")
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(runs.enumerated()), id: \.offset) { _, run in
                        HStack(spacing: 4) {
                            if run.color >= 0 && run.color < pattern.palette.count {
                                SwatchView(entry: pattern.palette[run.color], isSelected: false, showSymbol: pattern.showSymbols, size: 18)
                            } else {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(pattern.background.color)
                                    .frame(width: 18, height: 18)
                                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary, lineWidth: 1))
                                    .padding(3)
                            }
                            Text("\(run.count)×")
                                .font(.callout.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .shadow(radius: 6, y: 2)
    }
}
