import Glance
import Importer
import Model
import SwiftUI
import Tracker

/// The files (UI.md, "Files"): what was added from banks and brokers, how
/// far each account goes, and what only you can say. On iPhone it's a page
/// over Today, on the Mac and iPad a page of its own. Files can also be
/// dropped anywhere in the window.
struct FilesScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(FilesStore.self) private var files
    @Environment(PlanStore.self) private var plans
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    private var isWide: Bool { layout.isWide }

    var body: some View {
        let today = CalendarDate.today()
        let overview = files.overview(today: today)
        let words = FilesWords(today: today, locale: locale)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                questions(overview, words)
                if let plan = library.mainPlan, let answer = plans.mainAnswer?.answer {
                    FilesHero(answer: answer, plan: plan, isWide: isWide)
                }
                if !overview.rows.isEmpty {
                    LanesCard(overview: overview, words: words, counts: files.newCounts, isWide: isWide)
                }
                toSort
                if overview.isFirst {
                    Button("Add an Account Without Files…") { navigation.newAccount() }
                        .textButtonStyle()
                        .padding(.horizontal, Metrics.xs)
                }
            }
            .padding(layout.gutter)
            .frame(maxWidth: isWide ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle(title(overview))
        .overlay {
            if overview.rows.isEmpty, overview.unfiled.isEmpty, files.unread.isEmpty, !files.isAdding { empty }
        }
        .filesNotice()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isWide { addBar }
        }
        .toolbar {
            if isWide {
                ToolbarItem(placement: .primaryAction) { addButton }
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(isWide ? .automatic : .inline)
        .toolbarVisibility(isWide ? .automatic : .hidden, for: .tabBar)
        #endif
    }

    private func title(_ overview: FilesOverview) -> String {
        let found = overview.rows.count(where: \.hasFiles)
        return overview.isFirst && found > 0 ? "\(Wording.count(found, "account")) found" : "Files"
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No files yet", systemImage: AppSymbol.files)
        } description: {
            Text("Add CSV files from your bank or broker, for any days.")
        }
    }

    // MARK: Adding

    private var addButton: some View {
        Button("Add Files…", systemImage: "plus") { files.pick() }
            .labelStyle(.titleAndIcon)
            .buttonStyle(.borderedProminent)
            .disabled(!library.canEdit || files.isAdding)
            .accessibilityIdentifier("files.add")
    }

    private var addBar: some View {
        Button {
            files.pick()
        } label: {
            Group {
                if files.isAdding { ProgressView() } else { Text("Add Files…") }
            }
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!library.canEdit || files.isAdding)
        .accessibilityIdentifier("files.add")
        .padding(.horizontal, layout.gutter)
        .padding(.vertical, Metrics.s)
        .background(Palette.page)
    }

    // MARK: What only you can say

    @ViewBuilder
    private func questions(_ overview: FilesOverview, _ words: FilesWords) -> some View {
        ForEach(overview.unfiled) { file in
            FileAskCard(title: "Which account is this?",
                        detail: [file.file, words.contents(file, of: nil)].compactMap { $0 }.joined(separator: " · "),
                        open: { navigation.show(.filing(file.id)) })
        }
        ForEach(files.unread) { unread in
            let detail = "\(unread.file.name) · \(FilesWords.problem(unread.file.reason))"
            if unread.asksForColumns {
                FileAskCard(title: "What's in this file?", detail: detail, close: { files.forget(unread) },
                            open: { navigation.show(.columns(unread.id)) })
            } else {
                FileAskCard(title: "This file can't be read", detail: detail, close: { files.forget(unread) })
            }
        }
        ForEach(overview.rows) { row in
            if case .needsBalance(let day) = row.status {
                BalanceCard(account: row.account, day: day, words: words)
            }
        }
    }

    // MARK: To sort

    @ViewBuilder
    private var toSort: some View {
        let months = spendingStore.unsortedMonths
        let count = months.reduce(0) { $0 + $1.count }
        if count > 0 {
            CardRows {
                Button {
                    navigation.showSpending(SpendingPlace(month: months.last?.month), sheet: .sort(months.map(\.month)))
                } label: {
                    EmojiRow("\(Wording.count(count, "transaction")) to sort", emoji: "🏷️", detail: "No category yet")
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Your last Monday in one line, and how the files just added moved it.
private struct FilesHero: View {
    let answer: RetirementAnswer
    let plan: PlanDocument
    let isWide: Bool

    @Environment(PlanStore.self) private var plans

    var body: some View {
        let isWorking = plans.isRunning(plan.id, .checkIn) || plans.isRunning(plan.id, .base)
        let lastMonday = LastMonday(answer)
        let move = LastMondayMove(answer, of: plan.id, plans: plans).flatMap { $0.isSame ? nil : $0 }
        DuskHero(title: lastMonday == nil ? "Can I retire yet?" : "Your last Monday", date: lastMonday?.date,
                 words: answer.canRetireNow ? "Yes." : "Not yet",
                 line: move == nil ? lastMonday.map { AmountSentence(TodayText.ageAndFutures($0)) } : nil,
                 isWorking: isWorking, isCompact: true) {
            HStack(spacing: Metrics.m) {
                if let move { TodayMoveChip(move: move, onDusk: true) }
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                        .accessibilityLabel("Working it out")
                }
            }
        }
    }
}

/// A file that waits for an answer, or can't be read.
private struct FileAskCard: View {
    let title: String
    let detail: String
    var close: (() -> Void)?
    var open: (() -> Void)?

    init(title: String, detail: String, close: (() -> Void)? = nil, open: (() -> Void)? = nil) {
        self.title = title
        self.detail = detail
        self.close = close
        self.open = open
    }

    var body: some View {
        HStack(spacing: Metrics.s) {
            if let open {
                Button(action: open) {
                    HStack {
                        words
                        RowChevron()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                words
            }
            if let close {
                Button("Dismiss", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.mutedInk)
                    .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, Metrics.l)
        .padding(.vertical, Metrics.m)
        .cardSurface()
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(open == nil ? Palette.warning : Palette.accent, lineWidth: 2)
        }
    }

    private var words: some View {
        HStack(spacing: Metrics.m) {
            FileIcon()
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: detail)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A sheet of paper that says CSV.
struct FileIcon: View {
    var body: some View {
        Text(verbatim: "CSV")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Palette.secondaryInk)
            .padding(.bottom, 5)
            .frame(width: 32, height: 38, alignment: .bottom)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.border) }
            .accessibilityHidden(true)
    }
}

/// An account whose files have no balance: what was in it on their last day.
private struct BalanceCard: View {
    let account: Account
    let day: CalendarDate
    let words: FilesWords

    @Environment(FilesStore.self) private var files
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let amount = AmountInput.balance(from: text, isLiability: account.kind.isLiability, locale: locale)
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: account.kind.isLiability ? "What did you owe on \(account.name) on \(words.day(day))?"
                 : "What was in \(account.name) on \(words.day(day))?")
                .font(.app(.body).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
            HStack {
                OutlinedAmountField(title: "Balance", text: $text, currency: account.currency, isFocused: $isFocused)
                Spacer()
                Button("Save") {
                    guard let amount else { return }
                    let shown = AmountFormat.amount(abs(amount), currency: account.currency, locale: locale)
                    files.type(amount, of: account.id, on: day, saying: "\(account.name): \(amount: shown) on \(words.day(day))")
                }
                .buttonStyle(.borderedProminent)
                .disabled(amount == nil || !library.canEdit)
            }
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(Palette.accent, lineWidth: 2)
        }
    }
}

// MARK: - What just happened

extension View {
    /// What just happened to the files, over the bottom of the page, with
    /// *Undo* until something else happens or the page closes.
    func filesNotice() -> some View {
        modifier(FilesNotice())
    }
}

private struct FilesNotice: ViewModifier {
    @Environment(FilesStore.self) private var files

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let notice = files.notice {
                    FloatingPill(text: notice.text, isPersonal: true, undo: notice.canUndo ? { files.undo() } : nil)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityIdentifier("files.notice")
                }
            }
            .animation(.default, value: files.notice?.text)
            .onChange(of: files.notice?.text) { _, text in
                if let text { AccessibilityNotification.Announcement(text.text).post() }
            }
            .onDisappear { files.clearNotice() }
    }
}

#Preview("Files") {
    NavigationStack { FilesScreen() }
        .previewEnvironment()
}
