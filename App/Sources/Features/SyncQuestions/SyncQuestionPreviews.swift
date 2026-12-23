import DeviceSync
import Foundation
import Model
import SwiftUI

/// Made-up conflicts in the example library, for the previews.
private enum PreviewSync {
    static func conflict(_ path: String, _ location: [String], _ mac: JSONValue, _ phone: JSONValue) -> SyncConflict {
        SyncConflict(path: path, location: location, versions: [
            .init(value: mac, writtenAt: .now - 86_400, writer: "mac", device: "MacBook"),
            .init(value: phone, writtenAt: .now - 90_000, writer: "phone", device: "iPhone"),
        ])
    }

    static func balance(_ account: String, _ mac: JSONValue, _ phone: JSONValue) -> SyncConflict {
        conflict("history/2026/2026-09.json", ["valuations", "2026-09-30|\(account)", "balance"], mac, phone)
    }

    static func question(_ conflicts: SyncConflict...) -> SyncQuestion? {
        SyncReview(conflicts: conflicts, library: PreviewLibrary.library).questions.first
    }
}

#Preview("Two balances") {
    if let question = PreviewSync.question(PreviewSync.balance("fondo-pensione", "17875.12", "18775.12")) {
        SyncQuestionSheet(question: question).previewEnvironment()
    }
}

#Preview("Two amounts in a plan") {
    if let question = PreviewSync.question(PreviewSync.conflict("plans/base.json", ["spending", "retired"], "36000", "33600")) {
        SyncQuestionSheet(question: question).previewEnvironment()
    }
}

#Preview("A check-in done twice") {
    if let question = PreviewSync.question(PreviewSync.balance("fondo-pensione", "17875.12", "18775.12"),
                                           PreviewSync.balance("conto-deposito", "20100", "21000")) {
        SyncQuestionSheet(question: question).previewEnvironment()
    }
}
