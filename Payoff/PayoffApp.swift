import SwiftUI

@main
struct PayoffApp: App {
    @StateObject private var store = POSStore()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(store.settings.appearanceMode.colorScheme)
        }
    }
}
