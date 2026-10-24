import SwiftUI

/// Shown when the queue is empty: what you did, and the words to watch.
struct SessionSummaryView: View {
    let viewModel: ReviewSessionViewModel
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 14) {
                    BrandMark(size: 72)
                        .shadow(color: Color.theme.opacity(0.3), radius: 14, x: 0, y: 8)
                    StopHeadline(text: viewModel.reviewedCount == 0 ? "Nothing due" : "Done for now",
                                 font: .serif(.largeTitle, weight: .bold))
                    Text(viewModel.reviewedCount == 0
                         ? "Add words or come back when reviews are due."
                         : "Every rating is saved. Words you missed come back sooner.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                if viewModel.reviewedCount > 0 {
                    HStack(spacing: 8) {
                        stat("\(viewModel.reviewedCount)", "reviewed")
                        stat(viewModel.accuracy.map { "\(Int(($0 * 100).rounded()))%" } ?? "—", "correct")
                        if !viewModel.isPractice { stat("\(viewModel.newIntroduced)", "new words") }
                        stat("\(viewModel.minutesSpent)", "minutes")
                    }
                }

                if !viewModel.missed.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        CardHeader("Words to watch", systemImage: "eye", tone: .red)
                            .padding(.bottom, 6)
                        ForEach(Array(viewModel.missed.enumerated()), id: \.element.id) { index, word in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(word.term)
                                    .font(.serif(.headline))
                                Text(word.headlineMeaning)
                                    .font(.footnote)
                                    .foregroundStyle(Color.ink2)
                                if let hint = word.bestMnemonic?.mnemonic {
                                    Text(hint)
                                        .font(.footnote)
                                        .foregroundStyle(Tone.purple.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .overlay(alignment: .top) {
                                if index > 0 {
                                    Rectangle().fill(Color.hairline).frame(height: 1)
                                }
                            }
                        }
                    }
                    .cardSurface()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Done", action: onDone)
                .buttonStyle(.primaryAction)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)
                .background(Color.page)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.title2, design: .serif).weight(.bold).monospacedDigit())
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.ink2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
    }
}
