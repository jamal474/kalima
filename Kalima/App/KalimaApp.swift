import SwiftUI
import SwiftData

@main
struct KalimaApp: App {
    /// Word = your cards; ReviewLog = one row per rating (stats + future FSRS tuning).
    let container: ModelContainer = KalimaApp.makeContainer()

    init() {
        BrandFont.register()
        BrandAppearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }

    /// New fields are optional, so the existing store migrates automatically.
    /// If a migration ever fails, the old store is moved aside (not deleted) and
    /// a fresh one is created — cloud sync then restores your words.
    static func makeContainer() -> ModelContainer {
        let schema = Schema([Word.self, ReviewLog.self])
        let config = ModelConfiguration(schema: schema)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            print("⚠️ Data store couldn't open (\(error)). Backing it up and starting fresh.")
            let storeURL = config.url
            let backup = storeURL.deletingLastPathComponent()
                .appendingPathComponent("Kalima-store-backup-\(Int(Date().timeIntervalSince1970))", isDirectory: true)
            try? FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
            for suffix in ["", "-shm", "-wal"] {
                let file = URL(fileURLWithPath: storeURL.path + suffix)
                try? FileManager.default.moveItem(at: file, to: backup.appendingPathComponent(file.lastPathComponent))
            }
            do {
                return try ModelContainer(for: schema, configurations: [config])
            } catch {
                fatalError("Could not create the data store: \(error)")
            }
        }
    }
}
