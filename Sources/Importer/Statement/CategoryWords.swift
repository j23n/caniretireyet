import Foundation
import Model

/// The usual names of shops and words of bank statements, in Italian, German
/// and English, folded (lowercase, no accents), that suggest a spending
/// line's category (docs/IMPORT.md, "Categories") when no rule gives one.
/// Only the app's own categories (``Model/SpendingCategory/builtIn``) have
/// words; a category hidden in the library isn't suggested.
public enum CategoryWords {
    /// Each category's words (``suggestion(for:available:)`` says which
    /// wins when a text has several).
    static let words: [(category: CategoryID, words: [String])] = [
        ("groceries", [
            "esselunga", "coop", "ipercoop", "conad", "carrefour", "lidl", "aldi", "eurospin", "penny", "pam",
            "despar", "eurospar", "interspar", "spar", "bennet", "tigros", "unes", "iperal", "famila", "crai",
            "naturasi", "rewe", "edeka", "netto", "kaufland", "denns", "migros", "denner", "volg", "tesco", "sainsburys",
            "sainsbury", "asda", "waitrose", "morrisons", "supermercato", "supermarkt", "supermarket", "alimentari",
            "panificio", "panetteria", "macelleria", "fruttivendolo", "backerei", "metzgerei", "grocery", "groceries",
        ]),
        ("eating-out", [
            "ristorante", "trattoria", "pizzeria", "osteria", "rosticceria", "gelateria", "pasticceria", "bar",
            "caffe", "cafe", "restaurant", "gasthaus", "gasthof", "imbiss", "mcdonalds", "mcdonald", "burger king",
            "starbucks", "deliveroo", "just eat", "justeat", "glovo", "uber eats", "lieferando", "wolt", "pub",
        ]),
        ("transport", [
            "trenitalia", "italo", "trenord", "deutsche bahn", "sbb", "obb", "tfl", "bvg", "mvg", "flixbus", "uber",
            "taxi", "free now", "freenow", "esso", "shell", "agip", "tamoil", "totalenergies", "aral", "autostrade",
            "telepass", "parcheggio", "parking", "parkhaus", "carburante", "benzina", "tankstelle", "fuel", "petrol",
            "bollo auto", "car sharing", "share now",
        ]),
        ("travel", [
            "booking com", "airbnb", "ryanair", "easyjet", "lufthansa", "ita airways", "alitalia", "vueling",
            "wizz air", "wizzair", "expedia", "trivago", "hotel", "hostel", "albergo", "agriturismo", "volotea",
            "eurowings", "condor", "edreams",
        ]),
        ("shopping", [
            "amazon", "amzn", "zalando", "decathlon", "zara", "uniqlo", "primark", "mediaworld", "media markt",
            "mediamarkt", "unieuro", "euronics", "saturn", "ebay", "etsy", "douglas", "sephora", "ovs",
            "rinascente", "galeries lafayette", "ikea",
        ]),
        ("bills", [
            "enel", "a2a", "iren", "hera", "edison", "acea", "sorgenia", "vodafone", "tim", "windtre", "wind tre",
            "iliad", "fastweb", "telekom", "o2", "swisscom", "sunrise", "netflix", "spotify", "disney", "dazn",
            "bolletta", "bollette", "utenze", "canone", "abbonamento", "assicurazione", "versicherung", "insurance",
            "strom", "stadtwerke", "rundfunkbeitrag", "subscription",
        ]),
        ("health", [
            "farmacia", "parafarmacia", "apotheke", "pharmacy", "ospedale", "medico", "dentista", "zahnarzt", "arzt",
            "clinica", "poliambulatorio", "ottica", "optiker", "ticket sanitario", "fisioterapia", "physiotherapie",
            "krankenhaus", "doctor", "dentist",
        ]),
        ("home", [
            "affitto", "canone locazione", "miete", "rent", "condominio", "spese condominiali", "nebenkosten",
            "leroy merlin", "obi", "bauhaus", "hornbach", "bricocenter", "brico", "idraulico", "elettricista",
        ]),
    ]

    /// The category a line's words (``TextTools/words(_:)``) suggest among
    /// `available`: the one with the longest phrase in them, so "canone
    /// locazione" is rent though "canone" alone is a bill; of phrases as
    /// long, the one that comes first in the text, so "Esso Stazione Bar"
    /// is fuel; then the first of ``words``.
    static func suggestion(for words: [String], available: Set<CategoryID>) -> CategoryID? {
        guard !words.isEmpty else { return nil }
        var best: (category: CategoryID, length: Int, start: Int)?
        for entry in Self.words where available.contains(entry.category) {
            for text in entry.words {
                let phrase = text.split(separator: " ").map(String.init)
                guard let start = TextTools.position(of: phrase, in: words) else { continue }
                if let found = best, (found.length, -found.start) >= (phrase.count, -start) { continue }
                best = (entry.category, phrase.count, start)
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
