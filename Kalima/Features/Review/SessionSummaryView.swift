import SwiftUI

/// Shown when the queue is empty: what you did, and the words to watch.
struct SessionSummaryView: View {
    let viewModel: ReviewSessionViewModel
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: viewModel.reviewedCount == 0 ? "checkmark.seal.fill" : "party.popper.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(viewModel.reviewedCount == 0 ? Color.green : Color.orange)
                    .padding(.top, 30)

                VStack(spacing: 6) {
                    Text(viewModel.reviewedCount == 0 ? "Nothing due right now" : "Session complete")
                        .font(.title.bold())
                    Text(viewModel.reviewedCount == 0
                         ? "Add words or come back when reviews are due."
                         : "Every rating is saved. Missed words will come back sooner.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal)

                if viewModel.reviewedCount > 0 {
                    HStack(spacing: 10) {
                        stat("\(viewModel.reviewedCount)", "reviewed")
                        stat(viewModel.accuracy.map { "\(Int(($0 * 100).rounded()))%" } ?? "—", "correct")
                        if !viewModel.isPractice { stat("\(viewModel.newIntroduced)", "new words") }
                        stat("\(viewModel.minutesSpent)", "min")
                    }
                    .padding(.horizontal)
                }

                if !viewModel.missed.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Words to watch", systemImage: "eye")
                            .font(.headline)
                            .foregroundStyle(.orange)
                        ForEach(viewModel.missed) { word in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(word.term).font(.subheadline.bold())
                                Text(word.headlineMeaning)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let hint = word.bestMnemonic?.mnemonic {
                                    Text(hint)
                                        .font(.caption)
                                        .italic()
                                        .foregroundStyle(.purple)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(.horizontal)
                }

                Button("Finish", action: onDone)
                    .buttonStyle(.borderedProminent)
                    .tint(.theme)
                    .foregroundStyle(.black)
                    .padding(.bottom, 30)
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
