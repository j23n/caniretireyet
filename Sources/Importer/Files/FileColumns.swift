import Foundation
import Model

/// What a person can say a column of a file holds, when the app can't tell
/// by itself (UI.md, "Files").
public enum FileColumn: String, CaseIterable, Hashable, Sendable {
    case date, description, amount, moneyIn, moneyOut, balance
    case tradeType, instrument, quantity, price, fees

    /// The columns that only a list of trades has.
    public static let ofTrades: [FileColumn] = [.tradeType, .instrument, .quantity, .price, .fees]

    private func field(inTrades: Bool) -> ImportField? {
        switch self {
        case .date: .date
        case .description: inTrades ? .note : .description
        case .amount: .amount
        case .moneyIn: inTrades ? nil : .credit
        case .moneyOut: inTrades ? nil : .debit
        case .balance: inTrades ? nil : .balance
        case .tradeType: .type
        case .instrument: .instrument
        case .quantity: .quantity
        case .price: .price
        case .fees: .fees
        }
    }

    fileprivate static func mapping(_ columns: [Int: FileColumn]) -> (layout: ImportLayout, fields: [Int: ImportField]) {
        let isTrades = columns.values.contains { [.tradeType, .instrument, .quantity].contains($0) }
        return (isTrades ? .trades : .statement, columns.compactMapValues { $0.field(inTrades: isTrades) })
    }

    fileprivate init?(_ field: ImportField?) {
        guard let field, let column = Self.allCases.first(where: {
            $0.field(inTrades: false) == field || $0.field(inTrades: true) == field
        }) else { return nil }
        self = column
    }
}

extension ImportSession {
    /// A file with its columns as a person named them, by number from 1;
    /// the others are left out.
    public init(data: Data, columns: [Int: FileColumn]) throws(ImportError) {
        try self.init(data: data)
        let (layout, fields) = FileColumn.mapping(columns)
        proposeMapping(layout: layout)
        for column in 1...max(table.columnCount, 1) where column <= table.columnCount {
            let field = fields[column] ?? .ignore
            setMapping(ImportColumn(field: field == .date ? .ignore : field), forColumn: column)
        }
        if let date = fields.first(where: { $0.value == .date })?.key { setDateColumn(date) }
    }

    /// What the app takes each column for, by number from 1.
    public var fileColumns: [Int: FileColumn] {
        var found: [Int: FileColumn] = [:]
        for column in 1...max(table.columnCount, 1) {
            found[column] = column == dateColumn ? .date : FileColumn(mapping(forColumn: column)?.field)
        }
        return found
    }
}
