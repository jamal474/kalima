# scripts

| Script | What it does |
|---|---|
| `build-ipa.sh` | Builds `build/Kalima.ipa` for sideloading, without any personal keys. |
| `make-source.py` | Writes the SideStore/AltStore source for a release. Run by the release workflow. |
| `refresh-kalima.sh` | Rebuild + reinstall on your iPhone over Wi-Fi; renews the free 7-day signing when < 48 h left. `--force` always renews. |
| `install-auto-refresh.sh` | Runs the refresh daily via launchd (default 21:30). `--uninstall` removes it. |
| `cleanup-moved-files.sh` | One-time: deletes the "moved to …" stubs left by the folder reorganisation. |
| `render-app-icon.py` | Re-renders the app icon PNGs (light, dark, tinted) from the brand font. Needs Pillow. |

Logs: `~/Library/Logs/kalima-refresh.log`. Details: [../docs/SIDELOADING.md](../docs/SIDELOADING.md).
