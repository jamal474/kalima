# Architecture

SwiftUI + SwiftData, MVVM-ish: views own small `@Observable` view models, and
logic lives in plain types under `Scheduling/` and `Services/`.

## Data

| Type | File | Notes |
|---|---|---|
| `Word` | `Models/Word.swift` | One card. Dictionary data, AI enrichment, `srsData`. Fields added after v1 are **optional** so SwiftData migrates the old store without a crash. |
| `SRSData` | `Models/Word.swift` | Stored scheduling state: status, due date, FSRS stability/difficulty, reps, lapses. Legacy SM-2 fields kept for old data. |
| `ReviewLog` | `Models/ReviewLog.swift` | One row per rating. Used for today's counts, weekly rhythm, retention, and the new-words-per-day limit. Local only. |
| `WordFactory` | `Models/WordFactory.swift` | Builds a `Word` from a dictionary lookup + enrichment. |

Rule: **never add a non-optional stored property to `Word` or `SRSData`**.
Make it optional (or give it a default) or the app will crash on launch for
existing users.

## Flow of a new word

```
AddWordView ─▶ DictionaryService.lookup()      (MW → Free Dictionary fallback)
            ─▶ WordEnrichmentService.enrich()  (Groq → Gemini fallback, one JSON call)
            ─▶ WordFactory.make() ─▶ SwiftData ─▶ FirebaseService.uploadWord()
                                               ─▶ WidgetPublisher.publish()
```

## Flow of a review

```
DashboardView ─▶ ReviewSessionView ─▶ ReviewSessionViewModel.start()
                     builds queues: learning (by due) · new (daily quota) · review (lowest recall first)
              ─▶ submitRating() ─▶ SRSEngine.processReview() ─▶ FSRSScheduler.review()
                     writes SRSData + ReviewLog, re-queues learning steps
on dismiss    ─▶ FirebaseService.syncChanged()  +  WidgetPublisher.publish()
```

## Sync (optional)

Public releases have no cloud: `CloudConfig.isConfigured` is false, the sign-in
button is hidden and people use the app as a guest (`AuthManager.isGuest`).
Everything below applies only to copies built with a `GoogleService-Info.plist`
([CLOUD_SYNC.md](CLOUD_SYNC.md)). `BackupService` uses the same word encoding
for its backup files.

`FirebaseService` talks to Firestore over REST. Each `Word` has `updatedAt`
(set by `word.touch()`) and `lastSyncedAt`; only words with
`updatedAt > lastSyncedAt` upload. On launch, `pullAndMerge` adds cloud-only
words and takes the cloud copy when it's newer and the local word has no
unsynced edits. Encoding lives in `Services/Cloud/Word+Firestore.swift`.

**When you add a field to `Word`:** add it to `toFirestoreFields()` and
`applyFirestore(_:)` too.

## Where to add things

| You want to… | Put it in |
|---|---|
| a new screen | `Features/<Name>/` (view + its view model) |
| a reusable view | `UI/Components.swift` (check `docs/BRAND.md` first: it may exist) |
| a colour, corner size or button style | `UI/Theme.swift` (never a raw system colour in a screen) |
| a new API | `Services/<Area>/` |
| scheduling logic | `Scheduling/` (keep `FSRS.swift` pure Foundation) |
| something the widget also needs | `Shared/` |
| a user setting | `StudySettings` key + `@AppStorage` in `SettingsView` |

## Concurrency

The app target uses **Main Actor by default** (`SWIFT_DEFAULT_ACTOR_ISOLATION`).
Pure logic types (`FSRSScheduler`, `StudyDay`, `Shared/*`) are marked
`nonisolated` so tests and the widget can use them off the main actor.
