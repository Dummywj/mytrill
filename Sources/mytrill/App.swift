import SwiftUI

@main
struct MyTrillApp: App {
    var body: some Scene {
        Window("mytrill", id: "main") {
            List(Mode.allCases, id: \.self) { mode in
                Label(mode.rawValue, systemImage: mode.symbol)
            }
        }
    }
}
