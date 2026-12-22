# Hard Words widget

Sizes: small, medium, large (home screen), rectangular and inline (lock screen).
It rotates through your hardest words every 30 minutes.

- **→ (Next)**: show the next word now.
- **Quiz mode** (long-press → Edit Widget): hides the meaning until you tap **Reveal**.
- Tapping a word opens it in the app (`kalima://word/<id>`).

## How data gets there

The widget can't read SwiftData. Instead:

1. `WidgetPublisher.publish()` (app) picks up to 20 hard words and writes
   `widget-snapshot.json` into the App Group container
   (its name comes from the signing profile, see below), then reloads widget timelines.
2. `HardWordsProvider` (widget) reads that JSON and builds entries.

`publish()` runs on launch, after every session, after adding or deleting a
word, and when the app goes to the background.

The snapshot format lives in `Shared/WidgetSnapshot.swift`, which is compiled
into both targets.

## Files

```
KalimaWidget/
  KalimaWidgetBundle.swift   @main entry
  HardWordsWidget.swift      configuration, timeline provider, views
  HardWordsIntents.swift     config intent (quiz mode), Next, Reveal
  Info.plist                 extension point (excluded from target membership)
  KalimaWidget.entitlements  App Group
Shared/WidgetSnapshot.swift  JSON model + App Group read/write
```

## Troubleshooting

- **"No hard words yet"**: you need a few reviews with Again/Hard first. Until then it shows your shakiest learned words.
- **Signing error about App Groups**: in Xcode, select each target → Signing & Capabilities, check *App Groups* is ticked, and that both targets use the same team. A free account can register App Groups, but every new App ID counts toward the 10-per-week limit.
- **App Group names**: the entitlement uses `$(KALIMA_APP_GROUP)` from `Config/Kalima.xcconfig`, and SideStore and AltStore rename it again when they sign. So the code never hard-codes the name: `KalimaShared.appGroupID` reads it from the embedded provisioning profile.
- **Widget stuck on old words**: open the app once. The widget only knows what the app last published.
