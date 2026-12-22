import Foundation

/// Reads the provisioning profile that whoever signed this copy (Xcode,
/// SideStore, AltStore…) embedded in the bundle. nil in the simulator.
nonisolated enum EmbeddedProfile {

    static let expirationDate: Date? = plist?["ExpirationDate"] as? Date

    /// The App Groups this copy is really allowed to use. SideStore and AltStore
    /// rename groups when they re-sign, so the name in the source can't be trusted.
    static let appGroups: [String] = {
        let entitlements = plist?["Entitlements"] as? [String: Any]
        return entitlements?["com.apple.security.application-groups"] as? [String] ?? []
    }()

    /// The profile is signed data with an XML plist inside.
    private static var plist: [String: Any]? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound else { return nil }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        return (try? PropertyListSerialization.propertyList(from: xml, format: nil)) as? [String: Any]
    }
}
