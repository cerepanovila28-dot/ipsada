import SwiftUI
import UIKit

@main
struct RestoreApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var appID = ""
    @State private var error = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("Открыть приложение в App Store")
                .font(.headline)

            TextField("ID приложения (например 389801252)", text: $appID)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)

            Button("Открыть") { openInAppStore() }
                .buttonStyle(.borderedProminent)
                .disabled(appID.isEmpty)

            Button("Открыть App Store") {
                if let url = URL(string: "itms-apps://apps.apple.com") {
                    UIApplication.shared.open(url)
                }
            }

            Text("Покупки: App Store → профиль → Покупки")
                .font(.footnote)
                .foregroundColor(.secondary)

            if !error.isEmpty {
                Text(error).foregroundColor(.red).font(.footnote)
            }
        }
        .padding()
    }

    func openInAppStore() {
        guard let url = URL(string: "itms-apps://apps.apple.com/app/id\(appID)") else {
            error = "Неверный ID"
            return
        }
        UIApplication.shared.open(url) { ok in
            error = ok ? "" : "Не удалось открыть. Возможно, приложения нет в твоём аккаунте."
        }
    }
}
