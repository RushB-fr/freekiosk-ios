import SwiftUI

/// First-launch screen: asks for the page to display.
struct SetupView: View {
    @EnvironmentObject private var settings: KioskSettings
    @State private var urlText = ""
    @State private var showsError = false

    var body: some View {
        VStack(spacing: 16) {
            Text("FreeKiosk")
                .font(.largeTitle.bold())
            Text("Enter the address of the page to display.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            TextField("https://example.com", text: $urlText)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(start)
            if showsError {
                Text("Enter a valid http or https address.")
                    .foregroundStyle(.red)
            }
            Button("Start", action: start)
                .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: 480)
    }

    private func start() {
        showsError = !settings.setURL(urlText)
    }
}
