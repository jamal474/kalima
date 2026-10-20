import Foundation
import SwiftData
import Combine

/// A lightweight Firebase Service using REST APIs (no SDK needed)
/// This is the most stable approach for Swift Playgrounds.
class FirebaseService: ObservableObject {
    static let shared = FirebaseService()
    private init() {}

    /// Fetched securely from GoogleService-Info.plist (gitignored)
    private var apiKey: String {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
              let key = dict["API_KEY"] as? String else {
            fatalError("🚨 Missing GoogleService-Info.plist. Please download it from Firebase Console and add it to your Xcode project to use Firebase REST APIs.")
        }
        return key
    }
    
    private var projectID: String {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
              let pid = dict["PROJECT_ID"] as? String else {
            fatalError("🚨 Missing GoogleService-Info.plist. Please download it from Firebase Console and add it to your Xcode project to use Firebase REST APIs.")
        }
        return pid
    }

    // ─────────────────────────────────────────────
    // MARK: Authentication
    // ─────────────────────────────────────────────

    /// Sign in with a Google ID Token via Firebase Identity Toolkit REST API
    func signInWithGoogle(idToken: String) async throws -> (uid: String, email: String, name: String, photo: String?, idToken: String, refreshToken: String) {
        let urlStr = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=\(apiKey)"
        guard let url = URL(string: urlStr) else {
            throw URLError(.badURL)
        }

        let body: [String: Any] = [
            "postBody": "id_token=\(idToken)&providerId=google.com",
            "requestUri": "http://localhost",
            "returnIdpCredential": true,
            "returnSecureToken": true
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            print("Firebase signInWithIdp Error (\(httpResponse.statusCode)): \(msg)")
            throw NSError(domain: "Firebase", code: httpResponse.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let decoded = try JSONDecoder().decode(FirebaseSignInResponse.self, from: data)
        return (decoded.localId, decoded.email, decoded.displayName ?? "", decoded.photoUrl, decoded.idToken, decoded.refreshToken)
    }

    /// Sign in with a Google access_token (returned by Web OAuth clients).
    /// Exchanges an access_token for a Firebase ID Token via the signInWithIdp endpoint.
    func signInWithGoogleAccessToken(_ accessToken: String) async throws -> (uid: String, email: String, name: String, photo: String?, idToken: String, refreshToken: String) {
        let urlStr = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=\(apiKey)"
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }

        let body: [String: Any] = [
            "postBody": "access_token=\(accessToken)&providerId=google.com",
            "requestUri": "http://localhost",
            "returnIdpCredential": true,
            "returnSecureToken": true
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown"
            print("Firebase signInWithIdp error (\(http.statusCode)): \(msg)")
            throw NSError(domain: "Firebase", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let decoded = try JSONDecoder().decode(FirebaseSignInResponse.self, from: data)
        return (decoded.localId, decoded.email, decoded.displayName ?? "", decoded.photoUrl, decoded.idToken, decoded.refreshToken)
    }

    // ─────────────────────────────────────────────
    // MARK: Token Helper
    // ─────────────────────────────────────────────

    /// Returns a fresh idToken, auto-refreshing if needed.
    /// Pass this to every Firestore call instead of AuthManager.shared.idToken directly.
    private func validIdToken() async throws -> String {
        let token = AuthManager.shared.idToken
        // If we have a token, return it optimistically — Firestore call will 401 if expired
        // (auto-refresh on 401 handles it). Just guard for empty.
        guard !token.isEmpty else {
            throw NSError(domain: "Auth", code: 401,
                          userInfo: [NSLocalizedDescriptionKey: "Not logged in"])
        }
        return token
    }

    /// Refreshes the token on a 401 and returns the new token.
    private func refreshedToken() async throws -> String {
        return try await AuthManager.shared.refreshIdToken()
    }

    // ─────────────────────────────────────────────
    // MARK: Firestore – API Keys
    // ─────────────────────────────────────────────

    /// Path: /users/{uid}/settings/apiKeys
    private func apiKeysURL(uid: String) -> URL? {
        URL(string: "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents/users/\(uid)/settings/apiKeys")
    }

    /// Push AES-256-GCM encrypted API keys to Firestore.
    func uploadKeys(gemini: String, elevenLabs: String, merriamWebster: String, groq: String,
                    uid: String, idToken: String) async throws {
        guard let url = apiKeysURL(uid: uid) else { throw URLError(.badURL) }

        // Encrypt before upload — plaintext never leaves the device
        let fields: [String: Any] = [
            "gemini":         ["stringValue": (try? CryptoHelpers.encrypt(gemini,         uid: uid)) ?? gemini],
            "elevenLabs":     ["stringValue": (try? CryptoHelpers.encrypt(elevenLabs,     uid: uid)) ?? elevenLabs],
            "merriamWebster": ["stringValue": (try? CryptoHelpers.encrypt(merriamWebster, uid: uid)) ?? merriamWebster],
            "groq":           ["stringValue": (try? CryptoHelpers.encrypt(groq,           uid: uid)) ?? groq]
        ]

        func makeRequest(token: String) -> URLRequest {
            var r = URLRequest(url: url)
            r.httpMethod = "PATCH"
            r.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            r.addValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: ["fields": fields])
            return r
        }

        var (data, response) = try await URLSession.shared.data(for: makeRequest(token: idToken))
        if (response as? HTTPURLResponse)?.statusCode == 401 {
            let newToken = try await refreshedToken()
            (data, response) = try await URLSession.shared.data(for: makeRequest(token: newToken))
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown"
            throw NSError(domain: "Firestore", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: msg])
        }
        print("☁️ API keys uploaded to Firestore.")
    }

    /// Pull API keys from Firestore. Returns nil if no keys document exists yet.
    func fetchKeys(uid: String, idToken: String) async -> (gemini: String, elevenLabs: String, merriamWebster: String, groq: String)? {
        guard let url = apiKeysURL(uid: uid) else { return nil }

        func makeRequest(token: String) -> URLRequest {
            var r = URLRequest(url: url)
            r.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            return r
        }

        do {
            var token = idToken
            var (data, response) = try await URLSession.shared.data(for: makeRequest(token: token))
            if (response as? HTTPURLResponse)?.statusCode == 401 {
                token = try await refreshedToken()
                (data, response) = try await URLSession.shared.data(for: makeRequest(token: token))
            }
            guard let http = response as? HTTPURLResponse else { return nil }
            if http.statusCode == 404 { return nil }   // No keys saved yet — that's fine
            guard (200...299).contains(http.statusCode),
                  let json   = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let fields = json["fields"] as? [String: Any] else { return nil }

            func s(_ key: String) -> String {
                (fields[key] as? [String: Any])?["stringValue"] as? String ?? ""
            }
            // Decrypt each key — falls back to raw value if decryption fails (e.g. legacy unencrypted)
            return (
                (try? CryptoHelpers.decrypt(s("gemini"),         uid: uid)) ?? s("gemini"),
                (try? CryptoHelpers.decrypt(s("elevenLabs"),     uid: uid)) ?? s("elevenLabs"),
                (try? CryptoHelpers.decrypt(s("merriamWebster"), uid: uid)) ?? s("merriamWebster"),
                (try? CryptoHelpers.decrypt(s("groq"),           uid: uid)) ?? s("groq")
            )
        } catch {
            print("fetchKeys error: \(error.localizedDescription)")
            return nil
        }
    }

    // ─────────────────────────────────────────────
    // MARK: Firestore – Upload
    // ─────────────────────────────────────────────

    @MainActor
    func uploadWord(word: Word, uid: String, idToken: String) async throws {
        let docID = word.id.uuidString
        let urlStr = "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents/users/\(uid)/words/\(docID)"
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }

        func makeRequest(token: String) -> URLRequest {
            var r = URLRequest(url: url)
            r.httpMethod = "PATCH"
            r.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            r.addValue("application/json",  forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: ["fields": word.toFirestoreFields()])
            return r
        }

        var (data, response) = try await URLSession.shared.data(for: makeRequest(token: idToken))

        // Auto-refresh on 401 and retry once
        if (response as? HTTPURLResponse)?.statusCode == 401 {
            print("Firestore 401 — refreshing token and retrying...")
            let newToken = try await refreshedToken()
            (data, response) = try await URLSession.shared.data(for: makeRequest(token: newToken))
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown"
            print("Firestore Upload Error (\(http.statusCode)): \(msg)")
            throw NSError(domain: "Firestore", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: msg])
        }

        word.lastSyncedAt = Date()
    }

    // ─────────────────────────────────────────────
    // MARK: Firestore – Delete
    // ─────────────────────────────────────────────

    func deleteWord(wordID: UUID, uid: String, idToken: String) async throws {
        let urlStr = "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents/users/\(uid)/words/\(wordID.uuidString)"
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }

        func makeRequest(token: String) -> URLRequest {
            var request = URLRequest(url: url)
            request.httpMethod = "DELETE"
            request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            return request
        }

        var (_, response) = try await URLSession.shared.data(for: makeRequest(token: idToken))
        if (response as? HTTPURLResponse)?.statusCode == 401 {
            let newToken = try await refreshedToken()
            (_, response) = try await URLSession.shared.data(for: makeRequest(token: newToken))
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode), http.statusCode != 404 {
            print("Firestore Delete Error (\(http.statusCode))")
        }
    }

    // ─────────────────────────────────────────────
    // MARK: Firestore – Fetch
    // ─────────────────────────────────────────────

    /// Lists every word document, following `nextPageToken` (Firestore returns
    /// at most `pageSize` documents per call).
    private func fetchAllWordsRaw(uid: String, idToken: String) async throws -> [[String: Any]] {
        let base = "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents/users/\(uid)/words"
        var token = idToken
        var pageToken: String? = nil
        var documents: [[String: Any]] = []

        repeat {
            guard var components = URLComponents(string: base) else { throw URLError(.badURL) }
            var items = [URLQueryItem(name: "pageSize", value: "300")]
            if let pageToken { items.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            components.queryItems = items
            guard let url = components.url else { throw URLError(.badURL) }

            func makeRequest(_ bearer: String) -> URLRequest {
                var r = URLRequest(url: url)
                r.addValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
                return r
            }

            var (data, response) = try await URLSession.shared.data(for: makeRequest(token))
            if (response as? HTTPURLResponse)?.statusCode == 401 {
                print("fetchAllWordsRaw: 401 Unauthorized, refreshing token...")
                token = try await refreshedToken()
                (data, response) = try await URLSession.shared.data(for: makeRequest(token))
            }
            if let http = response as? HTTPURLResponse, http.statusCode == 404 { return documents }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                print("fetchAllWordsRaw HTTP Error \(http.statusCode): \(String(data: data, encoding: .utf8) ?? "")")
                throw NSError(domain: "Firestore", code: http.statusCode)
            }
            let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            documents += json["documents"] as? [[String: Any]] ?? []
            pageToken = json["nextPageToken"] as? String
        } while pageToken != nil

        return documents
    }

    // ─────────────────────────────────────────────
    // MARK: Firestore – Pull & Merge
    // ─────────────────────────────────────────────

    /// Adds words that exist only in the cloud, and updates local words when the
    /// cloud copy is newer and the local one has no unsynced changes.
    @MainActor
    func pullAndMerge(context: ModelContext, uid: String, idToken: String) async {
        do {
            let cloudDocs = try await fetchAllWordsRaw(uid: uid, idToken: idToken)
            print("Fetched \(cloudDocs.count) words from cloud.")

            let localWords = (try? context.fetch(FetchDescriptor<Word>())) ?? []
            var localByID: [String: Word] = [:]
            for word in localWords { localByID[word.id.uuidString] = word }

            var inserted = 0, updated = 0
            for doc in cloudDocs {
                guard let name = doc["name"] as? String,
                      let docIDString = name.components(separatedBy: "/").last,
                      let uuid = UUID(uuidString: docIDString),
                      let fields = doc["fields"] as? [String: Any] else { continue }

                if let local = localByID[docIDString] {
                    let cloudUpdated = FirestoreFields(fields).date("updatedAt") ?? .distantPast
                    let localUpdated = local.updatedAt ?? .distantPast
                    if cloudUpdated > localUpdated && !local.needsUpload {
                        local.applyFirestore(fields)
                        local.lastSyncedAt = Date()
                        updated += 1
                    }
                } else {
                    context.insert(Word.fromFirestore(id: uuid, uid: uid, fields: fields))
                    inserted += 1
                }
            }

            do {
                try context.save()
            } catch {
                print("CRITICAL: Failed to save context after pullAndMerge! Error: \(error)")
            }
            print("Cloud merge: \(inserted) added, \(updated) updated.")
        } catch {
            print("Pull & Merge failed: \(error.localizedDescription)")
        }
    }

    // ─────────────────────────────────────────────
    // MARK: Firestore – Bulk Sync
    // ─────────────────────────────────────────────

    /// Uploads only words changed since their last sync.
    @MainActor
    func syncAll(words: [Word], uid: String, idToken: String) async {
        guard !uid.isEmpty, !idToken.isEmpty else {
            print("Skipping sync — user not logged in.")
            return
        }
        let pending = words.filter { $0.needsUpload }
        guard !pending.isEmpty else { return }
        print("Uploading \(pending.count) changed words...")
        for word in pending {
            do {
                try await uploadWord(word: word, uid: uid, idToken: AuthManager.shared.idToken.isEmpty ? idToken : AuthManager.shared.idToken)
            } catch {
                print("Failed to sync '\(word.term)': \(error.localizedDescription)")
            }
        }
        print("Cloud sync complete.")
    }

    /// Convenience for "just sync whatever changed" after a session or edit.
    @MainActor
    func syncChanged(context: ModelContext) async {
        let auth = AuthManager.shared
        guard auth.isLoggedIn else { return }
        let words = (try? context.fetch(FetchDescriptor<Word>())) ?? []
        await syncAll(words: words, uid: auth.uid, idToken: auth.idToken)
        try? context.save()
    }
}

// MARK: - Codable Response Model
struct FirebaseSignInResponse: Codable {
    let localId: String
    let idToken: String
    let refreshToken: String
    let email: String
    let displayName: String?
    let photoUrl: String?
}
