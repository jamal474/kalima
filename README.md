# kalima.

An iOS app for learning GRE vocabulary. Add a word (or 10 at a time from the
built-in GRE list), get its dictionary meaning, its **root words**, three ranked
**mnemonics**, synonyms, and a GRE-style sentence. Then review it on a
**FSRS-6** schedule, the same memory model Anki uses.

![Platform](https://img.shields.io/badge/iOS-26-blue) ![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-orange) ![SwiftData](https://img.shields.io/badge/Data-SwiftData-red)

## What it does

| | |
|---|---|
| **Review** | FSRS-6 scheduling, target recall you choose (default 90%), learning steps inside the session, undo, next interval shown on each button |
| **GRE focus** | Test date + target word count → daily pace; no word is scheduled after test day; meaning groups for Sentence Equivalence |
| **Roots** | Etymology from Merriam-Webster, broken into prefix/root/suffix by AI; "same root" families |
| **Mnemonics** | One AI call per word → 3 typed mnemonics (sound-alike, root, story, link), pin your favourite |
| **Hard words** | Detected from difficulty + lapses; shown on the dashboard and in a home/lock-screen widget |
| **Sync** | Firebase REST (no SDK). Only changed words upload |

All APIs are free tiers: Merriam-Webster, Groq, Gemini (optional fallback), ElevenLabs (optional).

## Run it

1. Open `Kalima.xcodeproj` in Xcode 26.
2. Put your `GoogleService-Info.plist` in `Kalima/` (git-ignored).
3. Select your Personal Team for both targets (**Kalima** and **KalimaWidgetExtension**) under *Signing & Capabilities*.
4. Run on your iPhone. In the app's Settings, add a free **Groq** key and a **Merriam-Webster** key.

**Free Apple account?** Apps expire after 7 days. Run `bash scripts/install-auto-refresh.sh` once and your Mac reinstalls Kalima over Wi-Fi every day. See [docs/SIDELOADING.md](docs/SIDELOADING.md).

## Project layout

```
Kalima/                 the app target
  App/                  entry point, root view
  Resources/Fonts/      DM Serif Display (brand face)
  Models/               SwiftData models (Word, ReviewLog, Deck) + WordFactory
  Scheduling/           FSRS-6, SRSEngine bridge, StudyPlanner, StudySettings
  Services/
    AI/                 Groq, Gemini, WordEnrichmentService, backfill
    Dictionary/         Merriam-Webster + Free Dictionary, GRE word list
    Cloud/              Firebase auth/sync, Firestore encoding, key encryption
    Audio/              pronunciation (cached)
    System/             widget publishing, signing expiry, data migration
  Features/             one folder per screen: Dashboard, Review, AddWord,
                        WordDetail, Explore, Settings, Auth
  UI/                   Brand (mark, wordmark), Theme (colours, tones, corners,
                        button styles), Components (cards, tags, chips, roots…)
Shared/                 code compiled into both the app and the widget
KalimaWidget/           the Hard Words widget extension
KalimaTests/            unit tests (FSRS checked against py-fsrs numbers)
scripts/                auto-refresh, icon rendering, one-time cleanup
design/                 app icon source (SVG)
docs/                   developer notes
```

Xcode uses **folder-synced groups**: drop a file into a folder and it joins that
folder's target. Code needed by both the app and the widget goes in `Shared/`.

## Developer docs

- [Architecture](docs/ARCHITECTURE.md): how the pieces fit, data flow, where to add things
- [Scheduling](docs/SCHEDULING.md): FSRS-6, study day, session queue, hard words
- [Enrichment](docs/ENRICHMENT.md): dictionary, roots, mnemonic prompt, free API limits
- [Widget](docs/WIDGET.md): App Group snapshot, intents, troubleshooting
- [Sideloading](docs/SIDELOADING.md): beating the 7-day limit without paying
- [Brand](docs/BRAND.md): mark, wordmark, colours, type and voice

## Tests

`⌘U` in Xcode. `SRSEngineTests` checks the Swift FSRS port against reference
values from py-fsrs 6.1.0.
