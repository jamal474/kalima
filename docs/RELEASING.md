# Releasing

1. Set `MARKETING_VERSION` in `Config/Kalima.xcconfig`.
2. Add a `## vX.Y.Z — title` section at the top of `docs/CHANGELOG.md`. It becomes the release notes.
3. Merge to `main` and wait for CI to pass.
4. Tag that commit and push the tag:
   ```bash
   git tag v2.2.0 && git push origin v2.2.0
   ```

The release workflow builds `Kalima.ipa` on GitHub, writes `source.json` and
publishes both. SideStore and AltStore read
`releases/latest/download/source.json`, so everyone sees the update there.

Don't change the bundle ID in `scripts/build-ipa.sh`: updates would install as a
second, empty app.
