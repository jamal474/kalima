# Changelog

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
