# Enrichment: dictionary, roots, mnemonics

## Sources (all free)

| Source | Gives | Limit | Key |
|---|---|---|---|
| Merriam-Webster Collegiate | definitions, examples, audio, **etymology**, synonym paragraphs | 1,000 lookups/day, non-commercial | dictionaryapi.com |
| Free Dictionary API (dictionaryapi.dev) | fallback definitions, audio, synonyms | none published (be polite) | none |
| Groq `openai/gpt-oss-120b` | roots, mnemonics, sentence, groups (main) | free tier, per-minute and per-day caps | console.groq.com |
| Gemini `gemini-flash-latest` | same, used when Groq fails or is rate-limited | free tier | aistudio.google.com |
| ElevenLabs | natural pronunciation (optional, cached per word) | free monthly characters | elevenlabs.io |

Model notes (Oct 2026): `llama-3.3-70b-versatile` (Groq) shut down 16 Aug 2026,
and `gemini-2.0-flash` shut down 1 Jun 2026. Both were in v1, which is why
mnemonics stopped arriving. The services now try a list of models and skip
retired ones automatically. Edit `GroqService.models` / `GeminiService.models`
to change them.

## One call per word

`WordEnrichmentService.enrich()` sends the word, **every** dictionary sense,
and the **dictionary etymology**, and gets back strict JSON:

```json
{ "keySense": "...", "meaningGroup": "stubborn",
  "roots": [{"part":"ob","kind":"prefix","meaning":"against","origin":"Latin"}],
  "etymology": "...", "rootFamily": ["..."],
  "mnemonics": [{"type":"sound-alike","mnemonic":"...","explanation":"..."}],
  "sentence": "...", "synonyms": ["..."], "antonyms": ["..."] }
```

How the prompt raises quality:

- the dictionary etymology is treated as ground truth, so roots aren't invented; words with no useful roots return `[]`;
- `keySense` targets the sense the GRE tests, and mnemonics must point at it;
- mnemonics are typed, and the rules are explicit (a sound-alike must really sound alike when spoken; show the syllable split);
- the model drafts 6 or more privately and returns the best 3, strongest first;
- `meaningGroup` is chosen from a fixed list (`WordEnrichmentService.meaningGroups`) so synonym sets group consistently;
- "Try different ones" passes the current mnemonics as things to avoid;
- the optional Hindi/Urdu sound-alikes setting adds one more mnemonic type.

## Backfill

Settings → "Add roots & mnemonics to older words" runs
`EnrichmentBackfill`: one word at a time, waits out short rate limits, and
stops politely on long ones. Words added from the GRE list are enriched this
way too.

## Changing the output

1. Add the field to `WordEnrichment`, both schemas (`openAISchema`, `geminiSchema`) and the prompt.
2. Store it on `Word` as an **optional** property.
3. Map it in `apply(_:to:)`, `WordFactory`, and `Word+Firestore.swift`.
