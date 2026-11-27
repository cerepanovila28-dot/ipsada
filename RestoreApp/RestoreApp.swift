import SwiftUI
import UniformTypeIdentifiers
import Security

@main
struct SignerApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

// MARK: - Типы файлов

enum Kind: Identifiable {
    case ipa, p12, profile
    var id: Int { hashValue }
    var ext: String {
        switch self {
        case .ipa: return "ipa"
        case .p12: return "p12"
        case .profile: return "mobileprovision"
        }
    }
    var type: UTType { UTType(filenameExtension: ext) ?? .data }
}

// MARK: - Keychain для пароля

enum Vault {
    static func save(_ value: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrAccount as String: "p12password"]
        SecItemDelete(base as CFDictionary)
        var q = base
        q[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
    static func load() -> String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: "p12password",
                                kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
}

// MARK: - Модель

struct ProfileInfo {
    var name: String
    var team: String
    var expires: Date?
    var expired: Bool { (expires ?? .distantFuture) < Date() }
}

final class Store: ObservableObject {
    @Published var ipa: URL?
    @Published var p12: URL?
    @Published var profile: URL?
    @Published var password = Vault.load() { didSet { Vault.save(password); recheckP12() } }
    @Published var certName: String?
    @Published var certError: String?
    @Published var profileInfo: ProfileInfo?
    @Published var message: String?

    private var docs: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    func importFile(_ url: URL, kind: Kind) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let dest = docs.appendingPathComponent(url.lastPathComponent)
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: url, to: dest)
        } catch {
            message = "Не удалось скопировать файл: \(error.localizedDescription)"
            return
        }
        message = nil
        switch kind {
        case .ipa: ipa = dest
        case .p12: p12 = dest; recheckP12()
        case .profile: profile = dest; profileInfo = Self.readProfile(dest)
        }
    }

    func recheckP12() {
        certName = nil; certError = nil
        guard let p12, let data = try? Data(contentsOf: p12) else { return }
        var items: CFArray?
        let st = SecPKCS12Import(data as CFData,
                                 [kSecImportExportPassphrase as String: password] as CFDictionary,
                                 &items)
        guard st == errSecSuccess,
              let first = (items as? [[String: Any]])?.first,
              let ident = first[kSecImportItemIdentity as String] else {
            certError = st == errSecAuthFailed ? "Неверный пароль" : "Не удалось прочитать .p12"
            return
        }
        var cert: SecCertificate?
        SecIdentityCopyCertificate(ident as! SecIdentity, &cert)
        certName = cert.flatMap { SecCertificateCopySubjectSummary($0) as String? } ?? "Сертификат"
    }

    static func readProfile(_ url: URL) -> ProfileInfo? {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let s = text.range(of: "<?xml"),
              let e = text.range(of: "</plist>") else { return nil }
        let xml = String(text[s.lowerBound..<e.upperBound])
        guard let plistData = xml.data(using: .isoLatin1),
              let dict = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { return nil }
        return ProfileInfo(name: dict["Name"] as? String ?? "Профиль",
                           team: dict["TeamName"] as? String ?? "",
                           expires: dict["ExpirationDate"] as? Date)
    }

    var ready: Bool {
        ipa != nil && certName != nil && profileInfo != nil && profileInfo?.expired == false
    }

    func sign() {
        guard let ipa, let p12, let profile else { return }
        do {
            let out = try Signer.sign(ipa: ipa, p12: p12, password: password, profile: profile)
            message = "Готово: \(out.lastPathComponent)"
        } catch {
            message = error.localizedDescription
        }
    }
}

// MARK: - Ядро подписи (сюда подключается zsign)

enum Signer {
    struct NotImplemented: LocalizedError {
        var errorDescription: String? { "Ядро подписи (zsign) пока не подключено." }
    }
    static func sign(ipa: URL, p12: URL, password: String, profile: URL) throws -> URL {
        // Здесь должен вызываться zsign: распаковать ipa, подписать .app
        // сертификатом и профилем, упаковать в новый ipa и вернуть его URL.
        throw NotImplemented()
    }
}

// MARK: - Интерфейс

struct ContentView: View {
    @StateObject private var store = Store()
    @State private var picking: Kind?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.30),
                                    Color(red: 0.35, green: 0.18, blue: 0.60)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: "signature")
                        .font(.system(size: 54)).foregroundColor(.white)
                        .padding(.top, 24)
                    Text("IPA Signer")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    card(title: "1. Приложение (.ipa)", icon: "app.badge",
                         file: store.ipa?.lastPathComponent, kind: .ipa) { EmptyView() }

                    card(title: "2. Сертификат (.p12)", icon: "checkmark.seal",
                         file: store.p12?.lastPathComponent, kind: .p12) {
                        if store.p12 != nil {
                            SecureField("Пароль от .p12", text: $store.password)
                                .padding(12)
                                .background(Color(UIColor.secondarySystemBackground))
                                .cornerRadius(10)
                            if let n = store.certName {
                                status("Сертификат: \(n)", ok: true)
                            } else if let e = store.certError {
                                status(e, ok: false)
                            }
                        }
                    }

                    card(title: "3. Профиль (.mobileprovision)", icon: "doc.badge.gearshape",
                         file: store.profile?.lastPathComponent, kind: .profile) {
                        if let p = store.profileInfo {
                            status("\(p.name)\(p.team.isEmpty ? "" : " · \(p.team)")", ok: !p.expired)
                            if let d = p.expires {
                                Text((p.expired ? "Истёк: " : "Действует до: ")
                                     + d.formatted(date: .abbreviated, time: .omitted))
                                    .font(.footnote).foregroundColor(.secondary)
                            }
                        } else if store.profile != nil {
                            status("Не удалось прочитать профиль", ok: false)
                        }
                    }

                    Button { store.sign() } label: {
                        Label("Подписать", systemImage: "signature")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .foregroundColor(.white)
                            .background(LinearGradient(colors: [.blue, .purple],
                                                       startPoint: .leading, endPoint: .trailing))
                            .cornerRadius(14)
                            .opacity(store.ready ? 1 : 0.4)
                    }
                    .disabled(!store.ready)

                    if let m = store.message {
                        Text(m).font(.footnote).foregroundColor(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(20)
            }
        }
        .fileImporter(isPresented: Binding(get: { picking != nil },
                                           set: { if !$0 { picking = nil } }),
                      allowedContentTypes: [picking?.type ?? .data]) { result in
            if let kind = picking, case .success(let url) = result {
                store.importFile(url, kind: kind)
            }
        }
    }

    private func status(_ text: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
            Text(text).font(.footnote)
            Spacer()
        }
        .foregroundColor(ok ? .green : .red)
    }

    private func card<Content: View>(title: String, icon: String, file: String?, kind: Kind,
                                     @ViewBuilder extra: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.headline)
            Button { picking = kind } label: {
                HStack {
                    Image(systemName: file == nil ? "square.and.arrow.down" : "doc.fill")
                    Text(file ?? "Импортировать файл").lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote)
                }
                .padding(12)
                .background(Color(UIColor.secondarySystemBackground))
                .cornerRadius(10)
            }
            extra()
        }
        .padding(16)
        .background(.regularMaterial)
        .cornerRadius(20)
    }
}
