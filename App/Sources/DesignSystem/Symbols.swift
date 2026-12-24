import Model
import Tracker

// SF Symbol names used across the app, so a kind of thing has one icon.

extension AccountKind {
    /// The account kind's icon, e.g. for account rows and the add-account grid.
    var systemImage: String {
        switch self {
        case .cash: "banknote"
        case .savings: "building.columns"
        case .wallet: "wallet.bifold"
        case .brokerage: "chart.line.uptrend.xyaxis"
        case .crypto: "bitcoinsign.circle"
        case .metals: "circle.hexagongrid"
        case .pensionFund: "umbrella"
        case .tfr: "briefcase"
        case .property: "house"
        case .belongings: "bicycle"
        case .loan: "arrow.down.circle"
        case .mortgage: "house.lodge"
        case .creditCard: "creditcard"
        case .taxPot: "percent"
        default: "square.stack"
        }
    }

    /// An English name, e.g. "Pension fund".
    var displayName: String {
        switch self {
        case .cash: "Current account"
        case .savings: "Savings"
        case .wallet: "Wallet"
        case .brokerage: "Brokerage"
        case .crypto: "Crypto wallet"
        case .metals: "Precious metals"
        case .pensionFund: "Pension fund"
        // Italy's trattamento di fine rapporto, by what it is for anyone else.
        case .tfr: "Severance pay (TFR)"
        case .property: "Property"
        case .belongings: "Belongings"
        case .loan: "Loan"
        case .mortgage: "Mortgage"
        case .creditCard: "Credit card"
        case .taxPot: "Tax pot"
        case .other: "Other"
        default: rawValue
        }
    }
}

extension AccountGroup {
    /// The group's icon in the sidebar and section headers.
    var systemImage: String {
        switch self {
        case .cash: "banknote"
        case .investments: "chart.line.uptrend.xyaxis"
        case .cryptoAndGold: "bitcoinsign.circle"
        case .pension: "umbrella"
        case .property: "house"
        case .debts: "creditcard"
        case .other: "square.stack"
        }
    }
}

/// Icons for places in the app.
enum AppSymbol {
    static let today = "sun.max"
    /// So far: how you've been doing.
    static let soFar = "clock.arrow.circlepath"
    /// Ahead: the plan.
    static let ahead = "chart.line.uptrend.xyaxis"
    static let accounts = "list.bullet.rectangle"
    /// The new design's Budget.
    static let budget = "square.grid.2x2"
    static let life = "signpost.right"
    static let whatIf = "wand.and.stars"
    static let plan = "slider.horizontal.3"
    static let checkIn = "checklist"
    static let settings = "gearshape"
    static let importData = "square.and.arrow.down"
    static let instruments = "tag"
    static let sync = "arrow.triangle.2.circlepath.icloud"
    static let hideAmounts = "eye.slash"
    static let showAmounts = "eye"
    static let closed = "archivebox"
}
