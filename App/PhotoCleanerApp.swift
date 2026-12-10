import SwiftUI

@main
struct PhotoCleanerApp: App {
    init() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "-appLanguage"), idx + 1 < args.count {
            UserDefaults.standard.set(args[idx + 1], forKey: "appLanguage")
        }
        if let idx = args.firstIndex(of: "-testProtectRecentDays"), idx + 1 < args.count {
            UserDefaults.standard.set(args[idx + 1], forKey: "testProtectRecentDays")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
