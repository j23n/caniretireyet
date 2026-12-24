import CloudSync
import Storage
import SwiftUI

/// A calm status message: an icon, a title and a sentence, with an optional
/// action. Status colours only ever appear with the icon and the words
/// (UI.md, "Status colours"); nothing here scolds.
///
/// `personal` says which of its texts show the person's data, such as an
/// account's name, a date or a file's path: they're
/// `.privacySensitiveInFeedback()`, hidden in a feedback screenshot while the
/// rest of the banner and its action stay (App/README.md, "Feedback").
///
///     StatusBanner(.warning, "Fondo pensione: last value in May", personal: .title)
///     StatusBanner(.info, "Read-only", message: "…", action: ("Learn more", { … }))
struct StatusBanner: View {
    /// The texts that show the person's data.
    struct Personal: OptionSet, Hashable, Sendable {
        let rawValue: Int

        static let title = Personal(rawValue: 1 << 0)
        static let message = Personal(rawValue: 1 << 1)
    }

    enum Kind: Hashable, Sendable {
        case info
        case success
        case warning
        case error

        var systemImage: String {
            switch self {
            case .info: "info.circle"
            case .success: "checkmark.circle"
            case .warning: "exclamationmark.triangle"
            case .error: "xmark.octagon"
            }
        }

        /// The icon's: the design's accent, which its frame sets as the
        /// tint, unless the banner says how something went.
        var style: AnyShapeStyle {
            switch self {
            case .info: AnyShapeStyle(.tint)
            case .success: AnyShapeStyle(Palette.good)
            case .warning: AnyShapeStyle(Palette.warning)
            case .error: AnyShapeStyle(Palette.critical)
            }
        }
    }

    let kind: Kind
    let title: String
    var message: String?
    var personal: Personal = []
    var actionTitle: String?
    var action: (() -> Void)?
    /// What *Not Now* does, for a banner that only offers something.
    var notNow: (() -> Void)?

    init(_ kind: Kind, _ title: String, message: String? = nil, personal: Personal = [], actionTitle: String? = nil,
         action: (() -> Void)? = nil, notNow: (() -> Void)? = nil) {
        self.kind = kind
        self.title = title
        self.message = message
        self.personal = personal
        self.actionTitle = actionTitle
        self.action = action
        self.notNow = notNow
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Image(systemName: kind.systemImage)
                .foregroundStyle(kind.style)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback(personal.contains(.title))
                if let message {
                    Text(message)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback(personal.contains(.message))
                }
                if let actionTitle, let action {
                    HStack(spacing: Metrics.m) {
                        Button(actionTitle, action: action)
                        if let notNow { Button("Not Now", action: notNow) }
                    }
                    .font(.app(.footnote).weight(.semibold))
                    .buttonStyle(.borderless)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius / 1.5, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.cardRadius / 1.5, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The library's own state as banners: an upgrade of its format, read-only,
/// what sync needs, a failed save, files that couldn't be read, conflicts
/// that were merged or failed, and files a save copied to backups or kept
/// because they changed elsewhere. Shows nothing when all is well. Screens put
/// it at the top of their content; Today shows it in "Needs attention".
struct LibraryStatusBanners: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    /// What the upgrade did, open in a sheet; closing it dismisses the banner.
    @State private var shownUpgrade: LibraryUpgrade?

    /// Whether there's a banner to show: the body's conditions, for a
    /// screen that shows the banners in a card of its own (Today's
    /// "Needs attention").
    static func showsAny(for library: LibraryStore) -> Bool {
        library.upgrade != nil || library.isReadOnly || library.syncNotice != nil || library.lastError != nil
            || library.loadIssues.contains { $0.severity == .error }
            || !library.mergedConflicts.isEmpty || !library.conflictFailures.isEmpty || !library.saveNotices.isEmpty
    }

    var body: some View {
        VStack(spacing: Metrics.s) {
            if let upgrade = library.upgrade {
                StatusBanner(.info, LibraryUpgrade.title, message: upgrade.message, actionTitle: "Show details") {
                    shownUpgrade = upgrade
                }
            }
            if let reason = library.readOnlyReason {
                StatusBanner(.info, "Read-only", message: LibraryStoreError.readOnly(reason).message)
            }
            switch library.syncNotice {
            case .joinNeeded:
                StatusBanner(.info, "Your library moved", message: LibraryStoreError.joinNeeded.message,
                             actionTitle: "Show Sync") { navigation.show(.sync) }
            case .needsYou:
                StatusBanner(.warning, "Sync needs you",
                             message: "Your changes stay on this device until you choose what to do.",
                             actionTitle: "Show Sync") { navigation.show(.sync) }
            case .isInICloudDrive:
                StatusBanner(.info, "Your library isn't encrypted",
                             message: "It's in iCloud Drive as files that Apple could read. Turn on sync to move it.",
                             actionTitle: "Show Sync", action: { navigation.show(.sync) },
                             notNow: { library.keepInICloudDrive() })
            case nil:
                EmptyView()
            }
            if let error = library.lastError {
                StatusBanner(.error, "Something went wrong with the library", message: error, personal: .message,
                             actionTitle: "Dismiss") { library.dismissError() }
            }
            let errors = library.loadIssues.filter { $0.severity == .error }
            if !errors.isEmpty {
                StatusBanner(
                    .warning, errors.count == 1 ? "A file couldn't be read" : "\(errors.count) files couldn't be read",
                    message: errors.prefix(3).map(\.description).joined(separator: "\n"), personal: .message,
                    actionTitle: "Show details") { navigation.show(.files) }
            }
            if !library.mergedConflicts.isEmpty {
                let count = library.mergedConflicts.count
                StatusBanner(
                    .info, count == 1 ? "A sync conflict was merged" : "\(count) sync conflicts were merged",
                    message: library.mergedConflicts.first?.summary, personal: .message,
                    actionTitle: "Review") { navigation.show(.files) }
            }
            if !library.conflictFailures.isEmpty {
                StatusBanner(
                    .warning, "A sync conflict couldn't be merged",
                    message: library.conflictFailures.map(\.path).joined(separator: ", "), personal: .message,
                    actionTitle: "Show details") { navigation.show(.files) }
            }
            if !library.saveNotices.isEmpty {
                let count = library.saveNotices.count
                StatusBanner(
                    .warning, count == 1 ? "Saving found a file changed elsewhere"
                        : "Saving found \(count) files changed elsewhere",
                    message: library.saveNotices.first?.summary, personal: .message,
                    actionTitle: "Review") { navigation.show(.files) }
            }
        }
        .sheet(item: $shownUpgrade, onDismiss: { library.dismissUpgrade() }) { upgrade in
            LibraryUpgradeSheet(upgrade: upgrade)
        }
    }
}

#Preview("Banners") {
    VStack(spacing: Metrics.m) {
        StatusBanner(.warning, "Fondo pensione: last value in May", message: "Update it at your next check-in.")
        StatusBanner(.info, "A sync conflict was merged", message: "Merged 2 versions of history for 2026-09.",
                     actionTitle: "Review") {}
        StatusBanner(.error, "Couldn't save your changes", message: "The disk is full.")
        StatusBanner(.success, "Saved")
        StatusBanner(.info, LibraryUpgrade.title, message: LibraryUpgrade.example.message,
                     actionTitle: "Show details") {}
        LibraryStatusBanners()
    }
    .padding()
    .background(Palette.page)
    .previewEnvironment()
}
