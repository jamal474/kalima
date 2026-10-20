# Scheduling

## FSRS-6

`Scheduling/FSRS.swift` is a line-for-line port of py-fsrs 6.1 (verified on
22,599 simulated reviews, and covered by `KalimaTests/SRSEngineTests.swift`).

Each word has:

- **Stability (S)**: days until recall probability drops to 90%.
- **Difficulty (D)**: 1 (easy) to 10 (hard).
- **Retrievability (R)**: recall probability right now, from S and days elapsed.

The next interval is the number of days until R falls to your **target recall**
(Settings → Study, default 90%). Rating effects:

| Button | Effect |
|---|---|
| Again | S drops, D rises, word goes to (re)learning steps; a lapse is counted if it was learned |
| Hard | small S increase, D rises a little |
| Good | normal S increase; reviewing late earns a bigger boost |
| Easy | biggest S increase, D falls |

Learning steps: **1 min → 10 min**. Relearning: **10 min**. Both happen inside
the same session.

Old SM-2 cards are converted on first launch (`LegacyMigration`): S = old
interval, D from the old ease (Anki's formula).

## Study day

The day rolls over at **4 AM** (Settings → "New day starts at"). Cards due
"tomorrow" are due at 4 AM, so a morning session sees everything, and a review
at 1 AM still counts for the night before.

## Session queue (`ReviewSessionViewModel`)

1. Learning cards whose step is due now.
2. New cards, mixed in between reviews, up to the **daily** quota (Settings → New words per day).
3. Due reviews, **lowest recall first**: if you stop early, the riskiest words are done.
4. If nothing else is left, learning cards due in the next 20 min are pulled forward.

Undo keeps the last 20 ratings.

## Hard words and leeches

`Word.hardness` = D + 1.5 × lapses + a bump if the last rating was Again or Hard.
A word **is hard** when it has 2+ lapses, or hardness ≥ 8 after 2+ reviews. Hard
words feed the dashboard strip, the Practice mode (no schedule changes) and the
widget.

A word that lapses **4 times** (Settings key `study.leechThreshold`) gets a
`leech` tag. Fix its mnemonic, or write your own.

## GRE test date

With a test date set:

- `maximumInterval` = days until the test, so every word is seen once more before the exam;
- the dashboard shows the new-words/day pace that finishes your target two weeks early.

## Tuning later

`ReviewLog` keeps every rating (elapsed days, rating, S, D). After a few
thousand reviews you can export it and fit personal FSRS weights with the
optimizer in py-fsrs, then replace `FSRSScheduler.defaultWeights`.
