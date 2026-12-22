# Cloud sync (optional)

Released builds keep everything on the device. If you build the app yourself, you
can sync through your own free Firebase project.

1. In the [Firebase console](https://console.firebase.google.com), create a project and add an **iOS app** with your bundle ID (Xcode shows it under *Signing & Capabilities*).
2. Under **Authentication → Sign-in method**, turn on **Google**.
3. Create a **Firestore** database, then paste [`firestore.rules`](../firestore.rules) into its *Rules* tab and publish. Without these rules, other people may be able to read your data.
4. Download `GoogleService-Info.plist` and put it in `Kalima/`. Git ignores it. The app reads `API_KEY`, `PROJECT_ID` and `CLIENT_ID`; if `CLIENT_ID` is missing, turn on Google sign-in first and download the file again.
5. Build and run. The welcome screen now offers **Sign in with Google**.

If you used the app without an account before, choose Settings → **Sign in to sync** and your words are uploaded.
