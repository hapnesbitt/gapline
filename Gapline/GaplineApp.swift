import SwiftUI

@main
struct GaplineApp: App {
    @StateObject private var store = GameStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            GameView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .task { await store.load() }
                .onChange(of: scenePhase) { phase in   // one-argument form: iPadOS 16 has no other
                    if phase == .active { Task { await store.refreshIfNewDay() } }
                }
        }
    }
}

/// Arc's colors: black and amber.
enum Theme {
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.18)
    static let ink = Color(red: 0.06, green: 0.06, blue: 0.07)
    static let card = Color(red: 0.13, green: 0.13, blue: 0.14)
    static let dim = Color.white.opacity(0.6)
}
