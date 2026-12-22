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
| **Your data** | Stays on your device, no account needed. Save and restore a backup file; cloud sync is optional if you build your own copy |

Free, open source, and no ads. Definitions, the GRE list and reviews work straight away. Roots, mnemonics and GRE sentences need a free AI key (see below).

## Install

You need an iPhone or iPad on **iOS 26 or later**. kalima isn't on the App Store, so you install it with your own free Apple Account. Pick one:

| | You need | Keeping it working |
|---|---|---|
| **[SideStore](#sidestore-recommended)** (recommended) | Any computer, once | Refresh on the phone every 7 days |
| **[AltStore](#altstore)** | A Mac or Windows PC | Refreshes over Wi-Fi while AltServer runs on the computer |
| **[Xcode](#build-it-yourself)** | A Mac with Xcode 26 | Reinstall every 7 days, or let the script do it daily |

The 7 days are Apple's limit for free accounts. Refreshing keeps your words. Deleting the app deletes them, so save a backup first (Settings → Backup).

### SideStore (recommended)

1. Install [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) by following its guide. You use a computer once, with [iloader](https://github.com/nab138/iloader), and the free LocalDevVPN app on your phone.
2. With LocalDevVPN connected, open SideStore → **Sources** → **+** and paste:
   ```
   https://github.com/jamal474/Kalima/releases/latest/download/source.json
   ```
3. Open the **kalima** source and install the app. If you're asked about app extensions, keep them: that's the widget.

New versions then show up in SideStore. Once a week, connect LocalDevVPN and tap **Refresh All**.

### AltStore

Install [AltStore Classic](https://altstore.io), then add the same address under **Sources**.

You can also download `Kalima.ipa` from [Releases](https://github.com/jamal474/Kalima/releases/latest) and install it with any sideloading tool, but you won't get updates.

### Build it yourself

1. Clone the repo and open `Kalima.xcodeproj` in Xcode 26.
2. Under *Signing & Capabilities*, pick your team for both **Kalima** and **KalimaWidgetExtension**. The bundle ID adjusts to your team.
3. Run it on your iPhone.

`bash scripts/install-auto-refresh.sh` makes your Mac reinstall it every day so it never expires. See [docs/SIDELOADING.md](docs/SIDELOADING.md).

## Free keys (optional)

Add these in the app under Settings. Each has a **Get a key** link there.

| Key | Adds |
|---|---|
| [Groq](https://console.groq.com/keys) or [Gemini](https://aistudio.google.com/apikey) | Roots, mnemonics, synonyms and GRE-style sentences |
| [Merriam-Webster](https://dictionaryapi.com/register/index) | Better definitions, audio and etymology (non-commercial use) |
| [ElevenLabs](https://elevenlabs.io/app/settings/api-keys) | A more natural voice |

Your keys stay on your device, unless you build a copy with [cloud sync](docs/CLOUD_SYNC.md) and sign in. The words you add are sent to the services you use to look them up.

## Project layout

```
Config/                 version, bundle ID and signing settings
Kalima/                 the app target
  App/                  entry point, root view
  Resources/Fonts/      DM Serif Display (brand face)
  Models/               SwiftData models (Word, ReviewLog, Deck) + WordFactory
  Scheduling/           FSRS-6, SRSEngine bridge, StudyPlanner, StudySettings
  Services/
    AI/                 Groq, Gemini, WordEnrichmentService, backfill
    Dictionary/         Merriam-Webster + Free Dictionary, GRE word list
    Backup/             save and restore a backup file
    Cloud/              optional Firebase auth/sync, Firestore encoding, key encryption
    Audio/              pronunciation (cached)
    System/             widget publishing, signing expiry, data migration
  Features/             one folder per screen: Dashboard, Review, AddWord,
                        WordDetail, Explore, Settings, Auth
  UI/                   Brand (mark, wordmark), Theme (colours, tones, corners,
                        button styles), Components (cards, tags, chips, roots…)
Shared/                 code compiled into both the app and the widget
KalimaWidget/           the Hard Words widget extension
KalimaTests/            unit tests (FSRS checked against py-fsrs numbers)
scripts/                IPA build, store source, auto-refresh, icon rendering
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
- [Sideloading](docs/SIDELOADING.md): the 7-day limit and how to renew
- [Cloud sync](docs/CLOUD_SYNC.md): run your own Firebase sync
- [Releasing](docs/RELEASING.md): publish a new version
- [Brand](docs/BRAND.md): mark, wordmark, colours, type and voice

## Tests

`⌘U` in Xcode. `SRSEngineTests` checks the Swift FSRS port against reference
values from py-fsrs 6.1.0.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). To report a security issue, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). The bundled DM Serif Display font is under the [SIL Open Font License](Kalima/Resources/Fonts/DMSerifDisplay-OFL.txt).

GRE is a registered trademark of ETS. This project is not affiliated with or endorsed by ETS.
