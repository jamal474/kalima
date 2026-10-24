# Brand and components

**kalima** means "word" in Arabic. The mark is **"k."**: a word, defined.

Code: brand pieces in `Kalima/UI/Brand.swift`, tokens and button styles in `Kalima/UI/Theme.swift`, components in `Kalima/UI/Components.swift`. Mockups: the "kalima UI review" design canvas.

## Mark and wordmark

| | Use | Code |
|---|---|---|
| **k.** on slate blue | App icon, login, session summary | `BrandMark(size:)` |
| **kalima.** (orange full stop) | Dashboard header, login, Settings footer | `Wordmark(size:)` |

- Both are set in **DM Serif Display** (bundled in `Kalima/Resources/Fonts`, SIL Open Font License, registered at launch by `BrandFont.register()`).
- Icon source: `design/app-icon.svg`. Regenerate the PNGs with `python3 scripts/render-app-icon.py`.
- The brand name is written lowercase in the UI: "kalima".

## Colour

Warm paper behind, white cards on top, one blue for actions.

| Token | Light / dark | For |
|---|---|---|
| `Color.page` | `#F5F2EB` / `#0F1012` | Every screen's background (`.pageBackground()`) |
| `Color.card` | `#FFFFFF` / `#1C1D20` | Cards, lists, the review card |
| `Color.sunken` | `#F1EDE5` / `#26272B` | Tiles, fields and chips inside a card |
| `Color.field` | `#ECE7DE` / `#1E1F22` | Fields and round buttons sitting on the page |
| `Color.hairline` | `#E6E0D4` / `#2E3035` | Card borders and dividers. Cards have no shadows. |
| `Color.ink2` | `#6B665D` / `#A39E95` | Secondary text (≥ 4.6:1 everywhere) |
| `Color.theme` | `#6290C3` | Fills only: primary button, progress, selected chip. **Never text** (3.3:1). |
| `Color.themeInk` | `#3E6CA3` / `#8DB4E2` | Links, toolbar icons, app tint |
| `Color.stop` | `#FF9F43` | The orange full stop and the pinned-mnemonic star. Nothing else. |
| `Color.paper` | `#FBF8F2` | The letter on the icon |

**Tones** (`Tone.x.fill` / `Tone.x.ink`, ink on fill ≥ 5.4:1 in both modes):

| Tone | Means |
|---|---|
| `.blue` | New words, part of speech, secondary buttons, GRE sense |
| `.orange` | Learning, roots |
| `.green` | Review, Good, already in your list |
| `.red` | Again, forgotten, hard words, delete |
| `.purple` | Mnemonics only |
| `.teal` | Meaning groups only |
| `.neutral` | User tags, practice mode |

Rule: text is never a bright system colour (`.green`, `.orange`…). Use `Color.ink2`, `Color.themeInk` or a tone's `ink`.

## Shape and spacing

- Corners: **20** cards (`Radius.card`), **14** buttons, fields, tiles and panels (`Radius.block`), **capsule** tags and chips. The review card uses 24.
- Spacing: 16 screen edges, card padding and gap between cards; 12 between rows inside a card; 8 between chips and paired buttons.
- Smallest tap target 44. Primary buttons 54.

## Type

- **Display** (mark, wordmark): DM Serif Display.
- **Words are always serif** (New York), lowercase as spelled: 42 on the review card, 40 on the word page, `Font.serif(.headline)` in lists.
- **Card titles**: serif semibold via `.brandHeading()`. Navigation titles are serif app-wide (`BrandAppearance`).
- **Body**: system sans. Secondary text in `Color.ink2`.
- **Labels above a group**: `Eyebrow("Same root")`, 11 pt semibold caps.

## Components

| Component | Use |
|---|---|
| `.cardSurface()` | White card, hairline border, radius 20, padding 16 |
| `CardHeader(title, systemImage:, tone:) { trailing }` | First line of every card |
| `SectionCard(title, …) { content }` | Card + header in one |
| `.buttonStyle(.primaryAction)` | The one main action on a screen |
| `.buttonStyle(.secondaryAction)` / `.secondaryAction(.red, fullWidth: true)` | Tinted secondary actions |
| `.buttonStyle(.quietAction)` / `.quietAction(Tone.red.ink)` | Text-only actions |
| `TagView(text, tone:)`, `StatusTag(status:)`, `POSBadge(text:)` | Labels on a word |
| `WordChip(word, kind:)`, `ChipCloud(items:kind:)` | Words: `.plain`, `.inList` (tick), `.add` (dashed, tap to add), `.group` |
| `RootBreakdownView`, `RootsSection` | Roots as tiles; family chips |
| `MnemonicRow`, `.mnemonicPanel()` | Mnemonics; the panel marks the one shown on the review card |
| `StatStrip(items:)` | 2–4 numbers on a sunken strip |
| `PronounceButton(term:audioURL:)` | Round speaker button |
| `RatingButton` | Tinted Again / Hard / Good / Easy with the interval written out |

## Voice

- Short, plain, calm. Sentence case. No emoji.
- Say **words**, not cards. "Review", not "study session".
- A key headline may end with the orange full stop: `StopHeadline(text: "All caught up")`. Use it for moments of completion only.
