import Foundation
import Model

/// Where a price comes from and when it was saved, in words.
enum PriceWords {
    /// A source's name: "Yahoo Finance", "ECB", "Typed in".
    static func sourceName(_ source: DataSource) -> String {
        switch source {
        case .manual: "Typed in"
        case .yahoo: "Yahoo Finance"
        case .goldAPI: "gold-api.com"
        case .ecb: "ECB"
        case .eurostat: "Eurostat"
        case .bls: "BLS"
        case .ons: "ONS"
        case .import: "Imported"
        default: source.rawValue
        }
    }

    /// "Yahoo Finance · VWCE.DE".
    static func sourceText(_ source: DataSource?, symbol: String?) -> String? {
        let parts = [source.map(sourceName), symbol].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "09:41" today, "29 Sep, 09:41" on another day.
    static func time(_ date: Date, now: Date = Date(), locale: Locale = .current) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale))
    }

    /// The short name of an instrument: its ticker, a crypto's unit (BTC),
    /// else its name, else its ID.
    static func instrumentLabel(_ id: InstrumentID, instrument: Instrument?) -> String {
        guard let instrument else { return id.rawValue }
        if let ticker = instrument.ticker, !ticker.isEmpty { return ticker }
        if instrument.kind == .crypto { return instrument.unit.rawValue }
        return instrument.name
    }
}
