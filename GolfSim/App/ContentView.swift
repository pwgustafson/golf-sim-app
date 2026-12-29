import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            RangeView()
                .tabItem { Label("Range", systemImage: "scope") }
            SessionsView()
                .tabItem { Label("Sessions", systemImage: "list.bullet.rectangle") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
