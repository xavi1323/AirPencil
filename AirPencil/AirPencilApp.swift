import SwiftUI

@main
struct AirPencilApp: App {
    @State private var bluetooth = PencilBluetoothManager()

    var body: some Scene {
        WindowGroup {
            ContentView(bluetooth: bluetooth)
        }
    }
}
