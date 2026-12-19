import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: POSStore
    
    var body: some View {
        TabView {
            RegisterView()
                .tabItem { Label("Register", systemImage: "cart.fill") }
            InventoryView()
                .tabItem { Label("Inventory", systemImage: "shippingbox.fill") }
            ReportsView()
                .tabItem { Label("Reports", systemImage: "chart.bar.fill") }
            ScheduleView()
                .tabItem { Label("Schedule", systemImage: "calendar") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
    }
}
