# The 7-day limit (free Apple account)

With a free Apple ID, Xcode signs apps with a profile that expires after
**7 days**. After that the app won't open until it's reinstalled. Your data is
safe: reinstalling over the app keeps everything, and Firestore has a copy.

## Option 1: automatic refresh from your Mac (set up here)

`bash scripts/refresh-kalima.sh` rebuilds the app with your free account, renews
the profile when fewer than 48 hours are left, and installs it over Wi-Fi.
`bash scripts/install-auto-refresh.sh` runs it **every day** with launchd.

One-time setup:

1. Xcode → Settings → Accounts: your Apple ID is signed in.
2. Plug the iPhone in once, open Window → Devices and Simulators, and make sure it's paired (Developer Mode on).
3. In Terminal:
   ```bash
   cd "/Volumes/T7 Shield/Repo/Kalima"
   bash scripts/refresh-kalima.sh --force        # first run; watch it succeed
   bash scripts/install-auto-refresh.sh          # daily at 21:30 (or: … 7 45 for 07:45)
   ```

Requirements at refresh time: Mac awake (or it runs when it wakes), the T7
drive connected, iPhone on the same Wi-Fi. You get a macOS notification if it
fails; the log is `~/Library/Logs/kalima-refresh.log`.

The app also shows the expiry date in Settings, warns on the dashboard when
less than 2 days are left, and sends a notification 24 h and 3 h before.

Remove it with `bash scripts/install-auto-refresh.sh --uninstall`.

## Option 2: SideStore (no Mac needed after setup)

[SideStore](https://sidestore.io) re-signs apps on the phone itself using your
Apple ID and a small on-device VPN. Build an `.ipa` once, install it through
SideStore, and it refreshes in the background.

Trade-offs: third-party tool, your Apple ID signs in through it, the same
3-apps / 10-App-IDs limits apply, and the widget counts as an extra App ID.

## Option 3: Apple Developer Program ($99/year)

Profiles last a year and TestFlight works. Only worth it if you'll publish.
