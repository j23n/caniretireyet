import SwiftUI

/// Settings → About → Acknowledgments: the licenses of the libraries in the
/// app that ask for being shown. All of them come with encrypted sync
/// (docs/SYNC.md).
struct AcknowledgmentsScreen: View {
    /// A library, and its license in `App/Resources/Licenses`.
    struct Item: Identifiable {
        var name: String
        var file: String
        var id: String { file }

        /// The license's text, `nil` if it isn't in the app.
        var text: String? {
            Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
    }

    static let items = [
        Item(name: "Automerge", file: "Automerge"),
        Item(name: "SQLCipher", file: "SQLCipher"),
        Item(name: "Swift Crypto", file: "SwiftCrypto"),
    ]

    var body: some View {
        Form {
            Section {
                ForEach(Self.items) { item in
                    NavigationLink(item.name) { LicenseText(item: item) }
                }
            } footer: {
                Text("Last Monday uses these open source libraries.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Acknowledgments")
    }
}

private struct LicenseText: View {
    let item: AcknowledgmentsScreen.Item

    var body: some View {
        ScrollView {
            Text(verbatim: item.text ?? "")
                .font(.app(.footnote).monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle(item.name)
    }
}

#Preview("Acknowledgments") {
    NavigationStack { AcknowledgmentsScreen() }
        .previewEnvironment()
}
