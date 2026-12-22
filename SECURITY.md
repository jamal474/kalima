# Security

- Released builds contain no API keys and no cloud project. Your words and keys stay on your device.
- API keys you enter are kept in the app's preferences on your device. Backup files never include them.
- If you build a copy with cloud sync, your words and keys are stored in **your** Firebase project. Deploy `firestore.rules`, or other people could read them. The keys are encrypted there, but the encryption can be undone by anyone who can read the database.
- Install only from this repository's [Releases](https://github.com/jamal474/Kalima/releases) or its source address.

## Reporting a vulnerability

Please report security issues privately through [GitHub's private vulnerability reporting](https://github.com/jamal474/Kalima/security/advisories/new) rather than in a public issue. Include steps to reproduce and the version you tested.
