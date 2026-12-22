import SwiftUI
import AuthenticationServices
import CryptoKit

struct LoginView: View {
    @ObservedObject var auth = AuthManager.shared
    @State private var isLoading = false
    @State private var errorMessage: String?

    // The iOS client type supports PKCE (authorization code flow) with a custom scheme
    private let clientID       = CloudConfig.clientID
    private let callbackScheme = CloudConfig.callbackScheme
    private var redirectURI: String { callbackScheme + ":/oauth2redirect" }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)

            VStack(spacing: 20) {
                BrandMark(size: 112)
                    .shadow(color: Color.theme.opacity(0.35), radius: 20, x: 0, y: 12)
                Wordmark(size: 54)
                VStack(spacing: 8) {
                    Text("Words that stay with you")
                        .font(.serif(.title3, weight: .regular))
                    Text("Roots, mnemonics and spaced review for the GRE.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            }

            Spacer(minLength: 40)

            VStack(spacing: 14) {
                if isLoading {
                    ProgressView("Signing you in…")
                        .frame(height: 54)
                } else {
                    if CloudConfig.isConfigured {
                        inkButton("Sign in with Google", action: startGoogleSignIn)
                        Button("Continue without an account") { auth.continueAsGuest() }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.themeInk)
                            .frame(minHeight: 44)
                    } else {
                        inkButton("Start learning") { auth.continueAsGuest() }
                    }
                }

                if let error = errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Tone.red.ink)
                        .multilineTextAlignment(.center)
                }

                Text(CloudConfig.isConfigured
                     ? "Signing in backs up your words and progress, so nothing is lost when you reinstall."
                     : "No account needed. Your words stay on this device, and you can save a backup file in Settings.")
                    .font(.caption)
                    .foregroundStyle(Color.ink2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageBackground()
    }

    /// Ink on paper: black in light mode, off-white in dark mode.
    private func inkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.page)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Color.ink, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    // ─────────────────────────────────────────────
    // MARK: OAuth PKCE Flow
    // ─────────────────────────────────────────────

    func startGoogleSignIn() {
        isLoading = true
        errorMessage = nil

        // Step 1: Generate PKCE code_verifier and code_challenge
        let codeVerifier  = generateCodeVerifier()
        let codeChallenge = generateCodeChallenge(from: codeVerifier)

        // Step 2: Build the authorization URL (response_type=code for iOS client)
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id",             value: clientID),
            URLQueryItem(name: "redirect_uri",          value: redirectURI),
            URLQueryItem(name: "response_type",         value: "code"),
            URLQueryItem(name: "scope",                 value: "openid profile email"),
            URLQueryItem(name: "code_challenge",        value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]

        guard let authURL = components.url else {
            errorMessage = "Could not build authentication URL."
            isLoading = false
            return
        }

        // Step 3: Open Google login in a secure in-app browser
        let session = ASWebAuthenticationSession(
            url: authURL,
            callbackURLScheme: callbackScheme
        ) { callbackURL, error in
            DispatchQueue.main.async {
                isLoading = false

                // User cancelled — silently ignore
                if let err = error as? ASWebAuthenticationSessionError, err.code == .canceledLogin { return }
                if let err = error {
                    errorMessage = "Couldn't sign in: \(err.localizedDescription)"
                    return
                }

                // Step 4: Extract the authorization code from the redirect URL
                guard let callbackURL = callbackURL,
                      let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
                          .queryItems?.first(where: { $0.name == "code" })?.value else {
                    errorMessage = "Google didn't return a sign-in code. Please try again."
                    return
                }

                isLoading = true
                Task {
                    await handleAuthorizationCode(code, codeVerifier: codeVerifier)
                }
            }
        }

        session.presentationContextProvider = AuthPresentationContextProvider.shared
        session.prefersEphemeralWebBrowserSession = false
        session.start()
    }

    // ─────────────────────────────────────────────
    // MARK: Token Exchange
    // ─────────────────────────────────────────────

    /// Exchange authorization code for id_token, then sign into Firebase
    @MainActor
    private func handleAuthorizationCode(_ code: String, codeVerifier: String) async {
        do {
            // Step 5: Exchange code for tokens at Google's token endpoint
            // Native/iOS clients don't require a client_secret when using PKCE
            let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
            var tokenRequest = URLRequest(url: tokenURL)
            tokenRequest.httpMethod = "POST"
            tokenRequest.addValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

            let params = [
                "code=\(code)",
                "client_id=\(clientID)",
                "redirect_uri=\(redirectURI.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? redirectURI)",
                "code_verifier=\(codeVerifier)",
                "grant_type=authorization_code"
            ].joined(separator: "&")
            tokenRequest.httpBody = params.data(using: .utf8)

            let (tokenData, tokenResponse) = try await URLSession.shared.data(for: tokenRequest)
            if let http = tokenResponse as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let msg = String(data: tokenData, encoding: .utf8) ?? "Unknown"
                throw NSError(domain: "OAuth", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Token exchange failed: \(msg)"])
            }

            guard let tokenJSON = try? JSONSerialization.jsonObject(with: tokenData) as? [String: Any],
                  let idToken = tokenJSON["id_token"] as? String else {
                throw NSError(domain: "OAuth", code: -1, userInfo: [NSLocalizedDescriptionKey: "No id_token in token response"])
            }

            // Step 6: Sign into Firebase with the Google id_token
            let fbUser = try await FirebaseService.shared.signInWithGoogle(idToken: idToken)

            // Step 7: Update local session
            auth.updateAuth(
                uid:          fbUser.uid,
                email:        fbUser.email,
                name:         fbUser.name,
                photo:        fbUser.photo,
                token:        fbUser.idToken,     // Firebase ID token (what Firestore expects)
                refreshToken: fbUser.refreshToken
            )

        } catch {
            errorMessage = "Couldn't sign in: \(error.localizedDescription)"
            isLoading = false
        }
    }

    // ─────────────────────────────────────────────
    // MARK: PKCE Helpers
    // ─────────────────────────────────────────────

    private func generateCodeVerifier() -> String {
        var buffer = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, buffer.count, &buffer)
        return Data(buffer).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// ─────────────────────────────────────────────
// MARK: Presentation Context
// ─────────────────────────────────────────────

class AuthPresentationContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = AuthPresentationContextProvider()
    private override init() {}

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .filter { $0.activationState == .foregroundActive }
            .compactMap { $0 as? UIWindowScene }
            .first?.windows
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}
