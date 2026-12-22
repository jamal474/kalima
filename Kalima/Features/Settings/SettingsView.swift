import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @ObservedObject var auth = AuthManager.shared
    @Query private var words: [Word]
    @State private var backfill = EnrichmentBackfill.shared

    // Study
    @AppStorage(StudySettings.Key.newPerDay) private var newPerDay = StudySettings.defaultNewPerDay
    @AppStorage(StudySettings.Key.retention) private var retention = StudySettings.defaultRetention
    @AppStorage(StudySettings.Key.weeklyGoalDays) private var weeklyGoal = StudySettings.defaultWeeklyGoalDays
    @AppStorage(StudySettings.Key.dayStartHour) private var dayStartHour = StudySettings.defaultDayStartHour
    @AppStorage(StudySettings.Key.hindiMnemonics) private var allowHindi = false
    @AppStorage(StudySettings.Key.expiryReminder) private var expiryReminder = true
    // GRE goal
    @AppStorage(StudySettings.Key.testDate) private var testDateRaw: Double = 0
    @AppStorage(StudySettings.Key.targetWords) private var targetWords = StudySettings.defaultTargetWords

    // Keys
    @State private var geminiKey: String = ""
    @State private var elevenLabsKey: String = ""
    @State private var mwKey: String = ""
    @State private var groqKey: String = ""
    @State private var showSavedAlert = false

    // Backup
    @State private var backupDocument: BackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var backupMessage: String?

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private var testDate: Binding<Date> {
        Binding(
            get: { testDateRaw > 0 ? Date(timeIntervalSince1970: testDateRaw)
                                   : Calendar.current.date(byAdding: .month, value: 6, to: Date())! },
            set: { testDateRaw = $0.timeIntervalSince1970 }
        )
    }
    private var hasTestDate: Binding<Bool> {
        Binding(
            get: { testDateRaw > 0 },
            set: { on in
                testDateRaw = on ? (Calendar.current.date(byAdding: .month, value: 6, to: Date())!.timeIntervalSince1970) : 0
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                accountSection
                studySection
                greSection
                mnemonicSection
                backupSection
                signingSection
                keysSection
                dictionarySection

                Section {
                    Button("Save keys") {
                        auth.saveKeys(gemini: geminiKey, elevenLabs: elevenLabsKey, merriamWebster: mwKey, groq: groqKey)
                        showSavedAlert = true
                    }
                    .buttonStyle(.primaryAction)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    if auth.isLoggedIn {
                        Button(role: .destructive) {
                            auth.logout()
                            dismiss()
                        } label: {
                            HStack { Spacer(); Text("Sign out"); Spacer() }
                        }
                    }
                } footer: {
                    VStack(spacing: 6) {
                        Wordmark(size: 26)
                        Text("kalima means “word”. Version \(appVersion)")
                            .font(.caption)
                            .foregroundStyle(Color.ink2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page.ignoresSafeArea())
            .tint(Color.themeInk)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                geminiKey     = auth.geminiKey
                elevenLabsKey = auth.elevenLabsKey
                mwKey         = auth.merriamWebsterKey
                groqKey       = auth.groqKey
            }
            .onChange(of: expiryReminder) { _, _ in
                Task { await SigningStatus.scheduleExpiryReminders() }
            }
            .alert("Keys saved", isPresented: $showSavedAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(auth.isLoggedIn ? "They're stored on this device and in your account." : "They're stored on this device.")
            }
        }
    }

    // MARK: Sections

    private var accountSection: some View {
        Section("Account") {
            HStack(spacing: 16) {
                if let url = auth.profileImageURL {
                    AsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        ProgressView()
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.circle.fill")
                        .resizable()
                        .frame(width: 56, height: 56)
                        .foregroundStyle(Color.ink2)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(auth.isLoggedIn ? auth.userName : "On this device").font(.serif(.headline))
                    Text(auth.isLoggedIn ? auth.userEmail : "No account. Your words are saved here only.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                }
            }
            if !auth.isLoggedIn && CloudConfig.isConfigured {
                Button("Sign in to sync") {
                    dismiss()
                    auth.leaveGuestMode()
                }
            }
        }
    }

    private var studySection: some View {
        Section {
            Stepper("New words per day: \(newPerDay)", value: $newPerDay, in: 0...60, step: 5)
            Picker("Target recall", selection: $retention) {
                Text("85% · fewer reviews").tag(0.85)
                Text("90% · recommended").tag(0.90)
                Text("95% · exam week").tag(0.95)
            }
            Stepper("Weekly goal: \(weeklyGoal) days", value: $weeklyGoal, in: 1...7)
            Picker("New day starts at", selection: $dayStartHour) {
                ForEach(0..<7, id: \.self) { hour in
                    Text(hour == 0 ? "Midnight" : "\(hour) AM").tag(hour)
                }
            }
        } header: {
            Text("Study")
        } footer: {
            Text("Scheduling uses FSRS-6, the model Anki uses. Higher recall means more reviews but stronger memory. Reviews after midnight count for the previous day until the new day starts, so a late-night session doesn't break your streak.")
        }
    }

    private var greSection: some View {
        Section {
            Toggle("I have a test date", isOn: hasTestDate)
            if testDateRaw > 0 {
                DatePicker("GRE date", selection: testDate, in: Date()..., displayedComponents: .date)
            }
            Stepper("Target: \(targetWords) words", value: $targetWords, in: 100...3000, step: 50)
            if let required = StudySettings.requiredNewPerDay(startedWords: words.filter { !$0.srsData.isNew }.count) {
                LabeledContent("Pace needed", value: "\(required) new words/day")
            }
        } header: {
            Text("GRE goal")
        } footer: {
            Text("With a test date set, no word is scheduled later than test day, and the dashboard shows the pace that finishes new words two weeks early.")
        }
    }

    private var mnemonicSection: some View {
        Section {
            Toggle("Allow Hindi/Urdu sound-alikes", isOn: $allowHindi)
            let pending = EnrichmentBackfill.pendingCount(words)
            Button {
                if backfill.isRunning { backfill.cancel() } else { backfill.start(context: modelContext) }
            } label: {
                if backfill.isRunning {
                    HStack {
                        ProgressView()
                        Text("Updating \(backfill.done)/\(backfill.total)… tap to stop")
                    }
                } else {
                    Text("Add roots & mnemonics to older words (\(pending))")
                }
            }
            .disabled(!backfill.isRunning && pending == 0)
            if let message = backfill.message {
                Text(message).font(.footnote).foregroundStyle(Color.ink2)
            }
        } header: {
            Text("Mnemonics & roots")
        } footer: {
            Text("One free AI call per word gives roots, a meaning group, 3 ranked mnemonics, synonyms and a GRE-style sentence.")
        }
    }

    private var backupSection: some View {
        Section {
            Button("Save a backup file") {
                do {
                    backupDocument = BackupDocument(data: try BackupService.export(context: modelContext))
                    isExporting = true
                } catch {
                    backupMessage = "Couldn't make the backup: \(error.localizedDescription)"
                }
            }
            .disabled(words.isEmpty)
            .fileExporter(isPresented: $isExporting, document: backupDocument, contentType: .json,
                          defaultFilename: "kalima-backup") { result in
                switch result {
                case .success: backupMessage = "Backup saved."
                case .failure(let error): backupMessage = "Couldn't save the backup: \(error.localizedDescription)"
                }
            }
            Button("Restore from a backup") { isImporting = true }
                .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: restore)
            if let backupMessage {
                Text(backupMessage).font(.footnote).foregroundStyle(Color.ink2)
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("One file with your words, schedule and review history, but not your API keys. Restoring merges it with what's here and never deletes a word. Deleting the app deletes its words, so save a backup first.")
        }
    }

    private func restore(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let summary = try BackupService.restore(Data(contentsOf: url), context: modelContext)
            backupMessage = "Added \(summary.added), updated \(summary.updated), left \(summary.skipped) as they were."
        } catch {
            backupMessage = "Couldn't restore: \(error.localizedDescription)"
        }
    }

    private var signingSection: some View {
        Section {
            if let expiry = SigningStatus.expirationDate {
                LabeledContent("This install works until") {
                    Text(expiry, format: .dateTime.weekday(.abbreviated).day().month().hour().minute())
                }
            } else {
                Text("No expiry (simulator or paid account).").foregroundStyle(Color.ink2)
            }
            Toggle("Remind me before it expires", isOn: $expiryReminder)
        } header: {
            Text("App signing")
        } footer: {
            Text("Free Apple accounts sign apps for 7 days. \(SigningStatus.renewHint) Your words are kept.")
        }
    }

    private var keysSection: some View {
        Section {
            keyField(title: "Groq API Key", icon: "bolt.fill", color: Tone.green.ink,
                     caption: "Main AI engine, free tier.", link: "https://console.groq.com/keys",
                     text: $groqKey)
            keyField(title: "Gemini API Key", icon: "sparkles", color: Tone.purple.ink,
                     caption: "Backup AI, free tier (Gemini Flash).", link: "https://aistudio.google.com/apikey",
                     text: $geminiKey)
            keyField(title: "ElevenLabs API Key", icon: "waveform", color: Tone.orange.ink,
                     caption: "Optional natural voice. Audio is cached, so each word uses the free quota once.",
                     link: "https://elevenlabs.io/app/settings/api-keys",
                     text: $elevenLabsKey)
        } header: {
            Text("AI")
        } footer: {
            Text("With a free Groq or Gemini key you get roots, mnemonics and GRE sentences. Definitions and reviews work without any key. "
                 + (auth.isLoggedIn ? "Keys are stored on your device and in your cloud account." : "Keys are stored only on this device."))
        }
    }

    private var dictionarySection: some View {
        Section {
            keyField(title: "Merriam-Webster API Key", icon: "text.book.closed.fill", color: Tone.blue.ink,
                     caption: "Definitions, audio and etymology (roots). Free for non-commercial use.",
                     link: "https://dictionaryapi.com/register/index",
                     text: $mwKey)
        } header: {
            Text("Dictionary")
        } footer: {
            Text("Without a key, the free Free Dictionary API is used (no etymology).")
        }
    }

    private func keyField(title: String, icon: String, color: Color, caption: String,
                          link: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(title).font(.subheadline).fontWeight(.medium)
            } icon: {
                Image(systemName: icon).foregroundStyle(color)
            }
            Text(caption)
                .font(.caption)
                .foregroundStyle(Color.ink2)
                .padding(.leading, 28)
            if text.wrappedValue.isEmpty, let url = URL(string: link) {
                Link("Get a key", destination: url)
                    .buttonStyle(.borderless)   // only the link is tappable, not the row
                    .font(.caption.weight(.medium))
                    .padding(.leading, 28)
            }
            SecureField("Paste key here…", text: text)
                .font(.caption)
                .padding(.leading, 28)
                .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }
}
