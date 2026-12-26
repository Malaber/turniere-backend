import SwiftUI
import TurniereCore

struct BackendSettings: View {
    @AppStorage("testBackendURL") private var savedAddress = ""
    @Environment(\.dismiss) private var dismiss
    @State private var address: String
    let server: AppServer

    init(server: AppServer) {
        self.server = server
        _address = State(initialValue: (server == .production ? AppServer.beta : server).apiURL.absoluteString)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.text("server.current")) {
                    Text(server.apiURL.absoluteString)
                }
                Section {
                    TextField(L10n.text("server.url"), text: $address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.URL)
                        .accessibilityIdentifier("backend-url")
                    if AppServer(address: address) == nil {
                        Text(L10n.text("server.invalid")).foregroundStyle(.red)
                    }
                    if address != AppServer.beta.apiURL.absoluteString {
                        Button(L10n.text("server.prefill")) { address = AppServer.beta.apiURL.absoluteString }
                    }
                    Button(L10n.text("server.apply")) {
                        if let selected = AppServer(address: address) { select(selected) }
                    }
                    .disabled(AppServer(address: address) == nil)
                    .accessibilityIdentifier("backend-apply")
                } footer: {
                    Text(L10n.text("server.hint"))
                }
                if server != .production {
                    Button(L10n.text("server.restore")) { select(.production) }
                        .accessibilityIdentifier("backend-restore")
                }
            }
            .navigationTitle(L10n.text("server.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("action.cancel")) { dismiss() }
                }
            }
        }
    }

    private func select(_ selected: AppServer) {
        savedAddress = selected == .production ? "" : selected.apiURL.absoluteString
        dismiss()
    }
}
