import Prices
import SwiftUI

/// Settings › Check-ins & prices, for this device: the days after which an
/// account's latest value is old and listed with what's to do
/// (`AppPreferences.stalenessThreshold`), whether a check-in fetches prices,
/// and where they come from.
struct CheckInSettings: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                Picker("A value is old after", selection: $preferences.stalenessThreshold) {
                    ForEach(StalenessChoice.options(including: preferences.stalenessThreshold), id: \.self) { days in
                        Text(StalenessChoice.name(days)).tag(days)
                    }
                }
            } footer: {
                Text("Today then asks you to update the account.")
            }
            Section {
                Toggle("Fetch prices when a check-in opens", isOn: $preferences.fetchPricesOnCheckIn)
            } footer: {
                Text("Only symbols, dates and what you search for to find a symbol leave this device. "
                    + "You can type in any price yourself.")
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
        .navigationTitle("Check-ins & prices")
    }
}

/// The times after which a value is old, offered in Settings.
enum StalenessChoice {
    /// 45 days (the default), 3 months, 6 months and a year, in days.
    static let days = [45, 92, 183, 366]

    /// The choices, with `current` among them when it's another number.
    static func options(including current: Int) -> [Int] {
        days.contains(current) ? days : (days + [current]).sorted()
    }

    /// "45 days", "3 months", "6 months", "A year".
    static func name(_ days: Int) -> String {
        switch days {
        case 92: "3 months"
        case 183: "6 months"
        case 366: "A year"
        default: days == 1 ? "1 day" : "\(days) days"
        }
    }
}

#Preview("Check-ins and prices") {
    NavigationStack { CheckInSettings() }.previewEnvironment()
}
