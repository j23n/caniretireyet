import Model
import SwiftUI

/// Settings › Prices, for this device: whether the app fetches them
/// (`AppPreferences.fetchesPrices`), and where they come from.
struct PriceSettings: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                Toggle("Fetch prices", isOn: $preferences.fetchesPrices)
            } footer: {
                Text("Only symbols, dates and what you search for to find a symbol leave this device.")
            }
            Section {
                LabeledContent("ETFs, stocks and crypto", value: InstrumentForm.name(of: PriceProvider.yahoo))
                LabeledContent("Gold and silver", value: InstrumentForm.name(of: PriceProvider.goldAPI))
                LabeledContent("Exchange rates", value: "ECB, via Frankfurter")
                LabeledContent("Inflation", value: "Eurostat HICP, BLS (US), ONS (UK)")
            } header: {
                Text("Where prices come from")
            } footer: {
                Text("Yahoo Finance has no official interface for apps, so its prices may stop working without notice.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Prices")
    }
}

#Preview("Prices") {
    NavigationStack { PriceSettings() }.previewEnvironment()
}
