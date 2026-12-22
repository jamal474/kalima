import Foundation

/// Optional cloud sync settings, read from `GoogleService-Info.plist`.
///
/// The file is git-ignored and never part of a public release, so most copies
/// have no cloud: the app then keeps everything on the device. To run your own
/// sync, see docs/CLOUD_SYNC.md.
enum CloudConfig {
    static let apiKey = value("API_KEY")
    static let projectID = value("PROJECT_ID")
    /// The Google OAuth client of type iOS.
    static let clientID = value("CLIENT_ID")

    /// True when this copy can sign in and sync.
    static var isConfigured: Bool { !apiKey.isEmpty && !projectID.isEmpty && !clientID.isEmpty }

    /// Google's redirect scheme for iOS clients is the client ID reversed.
    static var callbackScheme: String {
        clientID.components(separatedBy: ".").reversed().joined(separator: ".")
    }

    private static func value(_ key: String) -> String {
        guard let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any] else { return "" }
        return dict[key] as? String ?? ""
    }
}
