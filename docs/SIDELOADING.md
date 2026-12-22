# The 7-day limit (free Apple Account)

With a free Apple Account, sideloaded apps stop opening after **7 days** until
they're signed again. Your data is safe: refreshing or reinstalling over the app
keeps everything. Deleting the app does not, so save a backup first
(Settings → Backup).

The app shows the expiry date in Settings, warns on the dashboard when less than
2 days are left, and sends a notification 24 h and 3 h before.

A free account can have 3 sideloaded apps at a time (SideStore is one of them)
and register 10 App IDs per week. kalima uses 2 App IDs: the app and its widget.

## AltStore, SideStore or iloader

See [Install](../README.md#install). To renew:

- **AltStore**: be on the same Wi-Fi as the computer running AltServer, tap **Refresh All**.
- **SideStore**: connect its VPN (WireGuard or LocalDevVPN), open SideStore, tap **Refresh All**.
- **iloader**: connect the phone and import the latest `Kalima.ipa` again.

## Built with Xcode: refresh automatically from your Mac

`bash scripts/refresh-kalima.sh` rebuilds the app with your free account, renews
the profile when fewer than 48 hours are left, and installs it over Wi-Fi.
`bash scripts/install-auto-refresh.sh` runs it **every day** with launchd.

One-time setup:

1. Xcode → Settings → Accounts: your Apple Account is signed in.
2. Open the project once and pick your team for both targets.
3. Plug the iPhone in once, open Window → Devices and Simulators, and make sure it's paired (Developer Mode on).
4. In Terminal, from the repo folder:
   ```bash
   bash scripts/refresh-kalima.sh --force        # first run; watch it succeed
   bash scripts/install-auto-refresh.sh          # daily at 21:30 (or: … 7 45 for 07:45)
   ```

Requirements at refresh time: Mac awake (or it runs when it wakes), iPhone on the same Wi-Fi. You get a macOS notification if it
fails; the log is `~/Library/Logs/kalima-refresh.log`.

Remove it with `bash scripts/install-auto-refresh.sh --uninstall`.

## Apple Developer Program ($99/year)

Profiles last a year and TestFlight works.
