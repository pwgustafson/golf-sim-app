import SwiftUI
import SwiftData

@main
struct GolfSimApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(for: [PracticeSession.self, Shot.self])
    }
}
