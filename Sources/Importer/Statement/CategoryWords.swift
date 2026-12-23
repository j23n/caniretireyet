import Foundation
import Model

/// The usual names of shops and words of bank statements, in Italian, German
/// and English, folded (lowercase, no accents), that suggest a spending
/// line's category (docs/IMPORT.md, "Categories") when no rule gives one.
/// Only the app's own groups and categories (``Model/SpendingCategory/builtIn``)
/// have words. A category hidden in the library isn't suggested: its group is.
public enum CategoryWords {
    /// Each category's words, and the group it's in (``suggestion(for:available:)`` says which
    /// wins when a text has several).
    static let words: [(category: CategoryID, group: CategoryID, words: [String])] = [
        ("supermarket", "groceries", [
            "esselunga", "coop", "ipercoop", "conad", "carrefour", "lidl", "aldi", "eurospin", "penny", "pam",
            "despar", "eurospar", "interspar", "spar", "bennet", "tigros", "unes", "iperal", "famila", "crai",
            "naturasi", "rewe", "edeka", "netto", "kaufland", "denns", "migros", "denner", "volg", "tesco",
            "sainsburys", "sainsbury", "asda", "waitrose", "morrisons", "supermercato", "supermarkt", "supermarket",
        ]),
        ("bakery", "groceries", [
            "panificio", "panetteria", "backerei",
        ]),
        ("groceries", "groceries", [
            "alimentari", "macelleria", "fruttivendolo", "metzgerei", "grocery", "groceries",
        ]),
        ("restaurants", "eating-out", [
            "ristorante", "trattoria", "pizzeria", "osteria", "rosticceria", "restaurant", "gasthaus", "gasthof",
            "imbiss", "mcdonalds", "mcdonald", "burger king", "deliveroo", "just eat", "justeat", "glovo",
            "uber eats", "lieferando", "wolt",
        ]),
        ("coffee", "eating-out", [
            "pasticceria", "bar", "caffe", "cafe", "starbucks",
        ]),
        ("eating-out", "eating-out", [
            "gelateria", "pub",
        ]),
        ("public-transport", "transport", [
            "trenitalia", "italo", "trenord", "deutsche bahn", "sbb", "obb", "tfl", "bvg", "mvg", "flixbus",
        ]),
        ("fuel", "transport", [
            "esso", "shell", "agip", "tamoil", "totalenergies", "aral", "carburante", "benzina", "tankstelle", "fuel",
            "petrol",
        ]),
        ("parking", "transport", [
            "parcheggio", "parking", "parkhaus",
        ]),
        ("transport", "transport", [
            "uber", "taxi", "free now", "freenow", "autostrade", "telepass", "bollo auto", "car sharing", "share now",
        ]),
        ("flights", "travel", [
            "ryanair", "easyjet", "lufthansa", "ita airways", "alitalia", "vueling", "wizz air", "wizzair", "volotea",
            "eurowings", "condor",
        ]),
        ("places-to-stay", "travel", [
            "booking com", "airbnb", "hotel", "hostel", "albergo", "agriturismo",
        ]),
        ("travel", "travel", [
            "expedia", "trivago", "edreams",
        ]),
        ("clothes", "shopping", [
            "zalando", "zara", "uniqlo", "primark", "ovs",
        ]),
        ("electronics", "shopping", [
            "mediaworld", "media markt", "mediamarkt", "unieuro", "euronics", "saturn",
        ]),
        ("shopping", "shopping", [
            "amazon", "amzn", "decathlon", "ebay", "etsy", "douglas", "sephora", "rinascente", "galeries lafayette",
            "ikea",
        ]),
        ("energy", "bills", [
            "enel", "a2a", "iren", "hera", "edison", "acea", "sorgenia", "strom", "stadtwerke",
        ]),
        ("phone", "bills", [
            "vodafone", "tim", "windtre", "wind tre", "iliad", "fastweb", "telekom", "o2", "swisscom", "sunrise",
        ]),
        ("streaming", "bills", [
            "netflix", "spotify", "disney", "dazn",
        ]),
        ("insurance", "bills", [
            "assicurazione", "versicherung", "insurance",
        ]),
        ("bills", "bills", [
            "bolletta", "bollette", "utenze", "canone", "abbonamento", "rundfunkbeitrag", "subscription",
        ]),
        ("drugstore", "health", [
            "farmacia", "parafarmacia", "apotheke", "pharmacy",
        ]),
        ("doctors", "health", [
            "ospedale", "medico", "dentista", "zahnarzt", "arzt", "clinica", "poliambulatorio", "krankenhaus",
            "doctor", "dentist",
        ]),
        ("health", "health", [
            "ottica", "optiker", "ticket sanitario", "fisioterapia", "physiotherapie",
        ]),
        ("rent", "home", [
            "affitto", "canone locazione", "miete", "rent",
        ]),
        ("home-repairs", "home", [
            "idraulico", "elettricista",
        ]),
        ("home", "home", [
            "condominio", "spese condominiali", "nebenkosten", "leroy merlin", "obi", "bauhaus", "hornbach",
            "bricocenter", "brico",
        ]),
    ]

    /// The category a line's words (``TextTools/words(_:)``) suggest among
    /// `available`: the one with the longest phrase in them, so "canone
    /// locazione" is rent though "canone" alone is a bill; of phrases as
    /// long, the one that comes first in the text, so "Esso Stazione Bar"
    /// is fuel; then the first of ``words``.
    /// A category that isn't available gives way to its group.
    static func suggestion(for words: [String], available: Set<CategoryID>) -> CategoryID? {
        guard !words.isEmpty else { return nil }
        var best: (category: CategoryID, length: Int, start: Int)?
        for entry in Self.words {
            guard let category = [entry.category, entry.group].first(where: available.contains) else { continue }
            for text in entry.words {
                let phrase = text.split(separator: " ").map(String.init)
                guard let start = TextTools.position(of: phrase, in: words) else { continue }
                if let found = best, (found.length, -found.start) >= (phrase.count, -start) { continue }
                best = (category, phrase.count, start)
            }
        }
        return best?.category
    }

    /// The category a line's text suggests among the visible categories of
    /// `settings` (``Model/LibrarySettings/visibleCategories``), if any.
    public static func suggestion(for text: String, settings: LibrarySettings) -> CategoryID? {
        suggestion(for: TextTools.words(text), available: Set(settings.visibleCategories.map(\.id)))
    }
}
