# Changelog

Each release is tagged `vX.Y.Z`. See [RELEASING.md](RELEASING.md).

## v2.2.1 — install help (Dec 2026)

- The expiry reminder no longer asks for LocalDevVPN, which Apple removed from the App Store.
- The reminder also covers copies installed with iloader.
- The install guide now recommends AltStore, and explains SideStore with WireGuard and installing with iloader.

## v2.2.0 — first public release (Dec 2026)

- No account needed: tap Start learning and your words stay on your device.
- Backup: save your words, schedule and review history to a file, and restore them on any device.
- Install and update from SideStore or AltStore with one source address.
- The widget works however the app was signed.
- Expiry reminders tell you how to renew the way you installed it.
- Settings links straight to each free key.
- Anyone can build it: pick a team in Xcode and the bundle ID follows. Cloud sync is now optional.

## v2.1 — one look (Oct 2026)

**Design**
- One set of colours, corners, type and components across every screen (`UI/Theme.swift`, `UI/Components.swift`, guide in `docs/BRAND.md`).
- Warm paper background with white, hairline-bordered cards. Three corner sizes instead of seven.
- Review card redesigned: the word sits in the middle of a real card, and the answer opens inside the same card. Rating buttons are calm tints with readable labels and the interval written out ("6 days"); white on green and orange was 2.2:1.
- Dashboard: "kalima." header with a search field, the word list in one card, words always in serif.
- All coloured text now passes 4.5:1 contrast. Fixed-size labels and the dark-only toast now follow Dynamic Type and dark mode.

**GRE sense**
- The GRE sense is labelled on the review card and the word page.
- Saving a word before the AI finishes (or when it hits the free limit) no longer loses the GRE sense, roots and mnemonics: they finish in the background.
- Root-family words on the word page can be tapped to add them.

## v2 — GRE edition (Oct 2026)

**Fixes**
- AI mnemonics were silently failing: both models were retired (Groq `llama-3.3-70b-versatile`, Gemini `gemini-2.0-flash`). They're now `openai/gpt-oss-120b` and `gemini-flash-latest`, with automatic fallback.
- Words rated Again in a session never came back until the next session. Learning steps now run inside the session.
- The new-word limit was per session; it's now per day.
- Firestore got the Google ID token instead of the Firebase one (every first call returned 401).
- Every launch uploaded every word. Now only changed words upload, and the word list is fetched page by page.
- `synonyms` actually held word forms. These moved to `forms`; real synonyms come from Merriam-Webster and the AI.

**Learning**
- FSRS-6 scheduler (replaces SM-2), verified against py-fsrs; existing cards converted.
- Study day rolls over at 4 AM; due reviews ordered by lowest recall first; new words mixed in.
- Undo, interval shown on each button, session summary with "words to watch".
- Hard-word detection, leech tagging, a Practice mode, and a home/lock-screen widget.

**GRE**
- Root words + etymology, root families, meaning groups (synonym sets), a GRE-style sentence per word.
- Test date + target words → daily pace; nothing is scheduled after test day.
- A built-in GRE starter list (~440 words), added 10 at a time.

**Project**
- Folders: App / Models / Scheduling / Services / Features / UI, plus Shared, KalimaWidget, docs, scripts.
- Auto-refresh scripts for the free 7-day signing.
