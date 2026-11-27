import SwiftUI
import UIKit

@main
struct RestoreApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var input = ""
    @State private var message: String? = nil
    @AppStorage("recentIDs") private var recentRaw = ""
    @FocusState private var focused: Bool

    private var recent: [String] {
        recentRaw.split(separator: ",").map(String.init)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.40, blue: 0.98),
                         Color(red: 0.62, green: 0.30, blue: 0.95),
                         Color(red: 0.95, green: 0.38, blue: 0.62)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    header
                    inputCard
                    if !recent.isEmpty { recentCard }
                    hintCard
                }
                .padding(20)
            }
        }
        .onTapGesture { focused = false }
    }

    // MARK: - Шапка

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.down.app.fill")
                .font(.system(size: 64))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
            Text("App Restore")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text("Быстро открой приложение в App Store по ID или ссылке")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.85))
        }
        .padding(.top, 30)
    }

    // MARK: - Ввод

    private var inputCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("ID или ссылка App Store", text: $input)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .focused($focused)
                    .submitLabel(.go)
                    .onSubmit { openApp() }
                if !input.isEmpty {
                    Button { input = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(14)
            .background(Color(UIColor.secondarySystemBackground))
            .cornerRadius(14)

            HStack(spacing: 12) {
                Button {
                    if let s = UIPasteboard.general.string { input = s }
                } label: {
                    Label("Вставить", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(UIColor.secondarySystemBackground))
                        .cornerRadius(12)
                }

                Button { openApp() } label: {
                    Label("Открыть", systemImage: "arrow.up.forward.app")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundColor(.white)
                        .background(
                            LinearGradient(
                                colors: [Color.blue, Color.purple],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                        .opacity(input.isEmpty ? 0.5 : 1)
                }
                .disabled(input.isEmpty)
            }

            if let message = message {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(message).font(.footnote)
                }
                .foregroundColor(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .background(.regularMaterial)
        .cornerRadius(22)
        .shadow(color: .black.opacity(0.15), radius: 14, y: 8)
    }

    // MARK: - Недавние

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Недавние")
                    .font(.headline)
                Spacer()
                Button("Очистить") { recentRaw = "" }
                    .font(.footnote)
            }

            ForEach(recent, id: \.self) { id in
                Button {
                    input = id
                    openApp()
                } label: {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundColor(.purple)
                        Text("id\(id)")
                            .foregroundColor(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .padding(12)
                    .background(Color(UIColor.secondarySystemBackground))
                    .cornerRadius(12)
                }
            }
        }
        .padding(18)
        .background(.regularMaterial)
        .cornerRadius(22)
        .shadow(color: .black.opacity(0.15), radius: 14, y: 8)
    }

    // MARK: - Подсказка

    private var hintCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Как это работает", systemImage: "info.circle.fill")
                .font(.headline)
            Text("Вставь ID (например 389801252) или всю ссылку из App Store. Откроется страница приложения. Если оно уже было на твоём Apple ID, появится кнопка загрузки из облака.")
                .font(.footnote)
                .foregroundColor(.secondary)
            Text("Свои покупки: App Store → профиль → Покупки.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial)
        .cornerRadius(22)
        .shadow(color: .black.opacity(0.15), radius: 14, y: 8)
    }

    // MARK: - Логика

    private func extractID(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty, t.allSatisfy({ $0.isNumber }) { return t }
        if let r = t.range(of: "id(\\d+)", options: .regularExpression) {
            return String(t[r].dropFirst(2))
        }
        return nil
    }

    private func openApp() {
        focused = false
        guard let id = extractID(input),
              let url = URL(string: "itms-apps://apps.apple.com/app/id\(id)") else {
            message = "Не удалось найти ID. Вставь число или ссылку вида .../id389801252"
            return
        }
        message = nil
        saveRecent(id)
        UIApplication.shared.open(url) { ok in
            if !ok {
                message = "Не удалось открыть App Store."
            }
        }
    }

    private func saveRecent(_ id: String) {
        var list = recent.filter { $0 != id }
        list.insert(id, at: 0)
        recentRaw = list.prefix(5).joined(separator: ",")
    }
}
