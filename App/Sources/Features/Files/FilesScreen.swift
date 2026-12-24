import Importer
import Model
import SwiftUI

/// Bringing in a bank's files in the new design (UI.md, "Files from the
/// bank"): how many lines there are, what becomes of each, and what still
/// needs an answer. Nothing is saved until the main button is tapped, and
/// the page then goes on to sorting.
///
/// Another kind of file (a spreadsheet, a broker's transactions), and
/// everything a bank's file changes, are on the import's own steps
/// (``ImportScreen``), over the same import.
///
/// On iPhone it's a sheet with an import of its own; on the Mac and iPad a
/// page that keeps its import (``ImportController/page``).
struct FilesScreen: View {
    /// What to do once the page is done when it's opened from a month's end,
    /// always as a sheet.
    struct Host {
        /// The check-in the lines are for.
        var checkIn: CalendarDate
        var close: () -> Void
        var sort: (YearMonth) -> Void
    }

    /// A file dropped on the window or opened with the app.
    private let file: URL?
    private let host: Host?

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @State private var sheetModel: ImportController
    /// The file ``take(_:)`` read last: its task runs again when the page
    /// comes back.
    @State private var takenFile: URL?
    /// Whether the import's own steps show for a bank's file.
    @State private var showsSteps = false

    init(file: URL? = nil) {
        self.file = file
        host = nil
        _sheetModel = State(initialValue: ImportController())
    }

    init(host: Host) {
        file = nil
        self.host = host
        _sheetModel = State(initialValue: ImportController(checkIn: host.checkIn))
    }

    private var isSheet: Bool { host != nil || navigation.layout == .tabs }
    private var model: ImportController { isSheet ? sheetModel : .page }

    var body: some View {
        let model = self.model
        ZStack {
            if model.flow.hasFile, !model.flow.isBatch || showsSteps && model.receipt == nil {
                ImportScreen(continuing: model, close: closeSteps)
            } else {
                FilesPage(model: model, isSheet: isSheet, showSteps: { step in
                    model.flow.show(step)
                    showsSteps = true
                }, close: close, sort: sort)
            }
        }
        // Taken out again, a file is back on the page, not in the steps it was brought in from.
        .onChange(of: model.receipt != nil) { _, isIn in if isIn { showsSteps = false } }
        .onAppear { model.libraryChanged(library.library) }
        .onChange(of: library.revision) { model.libraryChanged(library.library) }
        .task(id: file) { await take(file) }
    }

    /// Closes the sheet; the page is ready for the next files.
    private func close() {
        showsSteps = false
        if let host {
            host.close()
        } else if isSheet {
            navigation.sheet = nil
        } else {
            model.startOver()
        }
    }

    /// Goes on to sorting what they brought in.
    private func sort(_ month: YearMonth) {
        close()
        if let host { return host.sort(month) }
        navigation.showBudget(BudgetPlace(month: month))
        navigation.budgetPath.append(BudgetPage.sort(month))
    }

    /// Back from the import's own steps: closes once it's imported, returns
    /// to a bank's files, and leaves any other file.
    private func closeSteps() {
        showsSteps = false
        if model.receipt != nil {
            close()
        } else if !model.flow.isBatch {
            model.startOver()
        }
    }

    private func take(_ file: URL?) async {
        guard file != takenFile else { return }
        takenFile = file
        guard let file else { return }
        await model.open([file])
        navigation.clearPendingImport(file)
    }
}

/// ``FilesScreen`` for a bank's files, and before there are any.
private struct FilesPage: View {
    /// What opens over the page, for one of the files.
    private enum Sheet: Identifiable, Hashable {
        case columns(Int), days(Int)

        var id: Self { self }
    }

    let model: ImportController
    let isSheet: Bool
    /// Opens the import's own steps.
    let showSteps: (ImportStep) -> Void
    let close: () -> Void
    let sort: (YearMonth) -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var sheet: Sheet?
    @State private var isChoosing = false
    @State private var isTargeted = false
    @State private var isConfirmingUndo = false

    /// Closes the sheet for *Open Plan*; `nil` for the page.
    private var importClose: (@MainActor () -> Void)? {
        guard isSheet else { return nil }
        return { close() }
    }
    private var words: FilesWords { FilesWords(accounts: library.library.accounts, locale: locale) }

    var body: some View {
        let flow = model.flow
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                LibraryStatusBanners()
                if !flow.isBatch {
                    start(flow)
                } else if let receipt = model.receipt {
                    done(flow, receipt)
                } else {
                    waiting(flow)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(isTargeted ? Calm.quiet : Palette.page)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if flow.isBatch { mainButton(flow) }
        }
        .environment(\.importClose, importClose)
        .navigationTitle("Files")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar(flow) }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            add(urls)
            return true
        } isTargeted: { isTargeted = $0 }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: ImportFileReader.contentTypes,
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): if !urls.isEmpty { add(urls) }
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .columns: FileColumnsScreen(model: model)
            case .days: ImportFileDaysSheet(model: model)
            }
        }
        .confirmationDialog("Take these lines out again?", isPresented: $isConfirmingUndo, titleVisibility: .visible) {
            Button("Undo", role: .destructive) { Task { await model.undoImport(in: library) } }
        } message: {
            Text("Everything they changed goes back to how it was. What you changed since stays.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil },
                                                            set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ flow: ImportFlow) -> some ToolbarContent {
        if isSheet || flow.isBatch, model.receipt == nil {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: close).disabled(model.isWorking)
            }
        }
        if flow.isBatch, model.receipt == nil {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Files…", systemImage: "plus") { isChoosing = true }
            }
        }
    }

    private func add(_ urls: [URL]) {
        let model = self.model
        Task { await model.add(urls) }
    }

    // MARK: Before there's a file

    @ViewBuilder
    private func start(_ flow: ImportFlow) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: "📄")
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Text("Files from your bank")
                .font(.app(.title).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Save your transactions as a CSV file on your bank’s website, then choose it here. Several files at "
                + "once are fine, of one account or many.")
                .foregroundStyle(Palette.secondaryInk)
            Button("Choose Files…") { isChoosing = true }
                .buttonStyle(.calm(.main))
                .disabled(!library.canEdit)
            Text("A spreadsheet of what you had, or a broker’s transactions, work too.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .calmCard()
        if let problem = flow.problem {
            StatusBanner(.error, "The file can’t be read", message: problem, personal: .message)
        }
        if !library.library.importProfiles.isEmpty {
            NavigationLink("What’s Remembered of Your Banks") { ImportProfilesScreen() }
                .buttonStyle(.calm(.quiet))
        }
    }

    // MARK: Before they're in

    @ViewBuilder
    private func waiting(_ flow: ImportFlow) -> some View {
        let rows = flow.fileRows(locale: locale)
        header(flow.brought.map(FilesWords.title) ?? "Which account is it?", rows)
        if let brought = flow.brought, !brought.lines.isEmpty { FilesMosaic(brought: brought) }
        questions(flow, rows)
        if let brought = flow.brought, !brought.lines.isEmpty { counts(brought) }
        ForEach(rows) { FileCard(model: model, row: $0, change: changeColumns, showDays: showDays) }
        if flow.canShow(.preview) {
            Button("Everything It Changes…") { showSteps(.preview) }
                .buttonStyle(.calm(.quiet))
        }
    }

    /// The files by name, over what they are together.
    private func header(_ title: String, _ rows: [ImportFileRow]) -> some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: rows.count == 1
                 ? rows.map { row in row.bank.map { "\($0), \(row.name)" } ?? row.name }.joined()
                 : FilesWords.names(rows.compactMap(\.bank)).map { "\(rows.count) files, \($0)" }
                    ?? "\(rows.count) files")
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Calm.link)
                .privacySensitiveInFeedback()
            Text(verbatim: title)
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// What needs an answer first, or a look.
    @ViewBuilder
    private func questions(_ flow: ImportFlow, _ rows: [ImportFileRow]) -> some View {
        ForEach(flow.unreadableFiles, id: \.name) { file in
            StatusBanner(.warning, "\(file.name) can’t be read", message: file.reason, personal: [.title, .message])
        }
        let choices = flow.statementAccountChoices
        ForEach(rows.filter { row in !choices.contains { $0.id == row.account } }) { row in
            FileAccountCard(model: model, row: row, choices: choices)
        }
        ForEach(flow.batchFiles.filter { !$0.session.ambiguities.isEmpty }) { file in
            question("\(file.name) can be read in more than one way", action: "Check It") { changeColumns(file.id) }
        }
        ForEach(flow.reviewOpeningBalances) { asked in
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text(verbatim: asked.explanation)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                ImportReviewOpeningBalanceField(model: model, asked: asked)
            }
            .calmCard()
        }
        if flow.steps.contains(.accounts) {
            question("The files start before an account was opened, or after it was closed", action: "Look at It") {
                showSteps(.accounts)
            }
        }
        ForEach(flow.betweenFilesNotes(locale: locale).filter(\.isProblem)) { note in
            StatusBanner(.warning, note.text, personal: .title)
        }
        ForEach(flow.previewIssues, id: \.self) { StatusBanner(.warning, $0, personal: .title) }
        ImportReviewConflicts(model: model)
        let errors = flow.previews.flatMap(\.preview.cellErrors)
        if !errors.isEmpty {
            question("\(Wording.count(Set(errors.map(\.row)).count, "row")) can’t be read", action: "Look at It") {
                showSteps(.preview)
            }
        }
    }

    private func question(_ text: String, action: String, act: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: text)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
            Button(action, action: act).buttonStyle(.calm(.quiet))
        }
        .calmCard()
    }

    private func counts(_ brought: LinesBroughtIn) -> some View {
        let kinds = LinesBroughtIn.Kind.allCases.filter { !brought.lines($0).isEmpty }
        return Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Metrics.l, verticalSpacing: Metrics.l) {
            ForEach(kinds, id: \.self) { kind in
                let lines = brought.lines(kind)
                GridRow {
                    Text(verbatim: "\(lines.count)")
                        .font(.app(.title2).bold())
                        .monospacedDigit()
                        .foregroundStyle(kind == .toSort ? Calm.link : kind == .here ? Palette.secondaryInk : Palette.ink)
                        .gridColumnAlignment(.trailing)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: FilesWords.title(kind))
                            .font(.app(.body).weight(.semibold))
                            .foregroundStyle(Palette.ink)
                            .accessibilityLabel("\(lines.count) \(FilesWords.title(kind))")
                        Text(verbatim: words.detail(kind, lines))
                            .font(.app(.callout))
                            .foregroundStyle(Palette.secondaryInk)
                            .privacySensitiveInFeedback(FilesWords.isPersonal(kind))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .calmCard()
    }

    private func changeColumns(_ file: Int) {
        model.flow.showBatchFile(file)
        sheet = .columns(file)
    }

    private func showDays(_ file: Int) {
        model.flow.showBatchFile(file)
        sheet = .days(file)
    }

    // MARK: Once they're in

    @ViewBuilder
    private func done(_ flow: ImportFlow, _ receipt: ImportReceipt) -> some View {
        header(receipt.isUndone ? "Taken out again" : flow.brought.map(FilesWords.doneTitle) ?? "They’re in",
               flow.fileRows(locale: locale))
        if receipt.isUndone {
            Text(verbatim: (["What you changed since stays:"] + receipt.undoNotes).joined(separator: "\n"))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        } else if let brought = flow.brought {
            FilesMosaic(brought: brought)
            counts(brought)
        }
        ImportAnswerFollowUp(model: model, receipt: receipt)
        FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
            if receipt.canUndo {
                Button("Undo") { isConfirmingUndo = true }
                    .disabled(model.isWorking || !library.canEdit)
            }
            if monthToSort != nil {
                Button("Later", action: close)
            }
        }
        .buttonStyle(.calm(.quiet))
    }

    /// The month to sort once the lines are in.
    private var monthToSort: YearMonth? {
        guard let receipt = model.receipt, !receipt.isUndone else { return nil }
        return model.flow.brought?.monthToSort
    }

    // MARK: The main button

    private func mainButton(_ flow: ImportFlow) -> some View {
        VStack(spacing: Metrics.s) {
            if model.receipt != nil {
                if let month = monthToSort, let title = flow.brought.flatMap(words.sort) {
                    wide(title) { sort(month) }
                        .privacySensitiveInFeedback()
                } else {
                    wide("Done", action: close)
                }
            } else if isAllHere(flow) {
                wide("Done", action: close)
            } else {
                let blockers = flow.blockers
                if let reason = flow.continueHint ?? blockers.first {
                    Text(verbatim: reason)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
                wide(FilesWords.bringIn(flow.brought)) { Task { await model.runImport(in: library) } }
                    .disabled(!blockers.isEmpty || flow.needsStatementAccount || model.isWorking || !library.canEdit)
            }
        }
        .frame(maxWidth: Metrics.readableWidth)
        .padding(.horizontal, layout.gutter)
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: .infinity)
        .background(Palette.page)
    }

    private func wide(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.calm(.main))
    }

    /// Whether the files have nothing the library lacks.
    private func isAllHere(_ flow: ImportFlow) -> Bool {
        guard let brought = flow.brought, !brought.lines.isEmpty, brought.newCount == 0 else { return false }
        return flow.planned?.hasChanges != true && !flow.needsStatementAccount && flow.reviewConflicts().isEmpty
    }
}

/// The lines as small tiles in their group's color, by day. A long file
/// shows its latest ones.
private struct FilesMosaic: View {
    let brought: LinesBroughtIn

    @Environment(LibraryStore.self) private var library
    private static let limit = 66

    var body: some View {
        let shown = brought.lines.suffix(Self.limit)
        VStack(alignment: .leading, spacing: Metrics.s) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 30, maximum: 40), spacing: 6)], alignment: .leading,
                      spacing: 6) {
                ForEach(shown) { tile($0) }
            }
            .privacySensitiveInFeedback()
            if shown.count < brought.lines.count {
                Text("The latest \(shown.count) of them")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        // The rows under it say the same in words.
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func tile(_ line: LinesBroughtIn.Line) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let settings = library.settings
        switch line.kind {
        case .here:
            shape.strokeBorder(Palette.border, lineWidth: 1).frame(height: 30)
        case .toSort:
            Text(verbatim: "?")
                .font(.app(.callout).bold())
                .foregroundStyle(Calm.link)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(Palette.card, in: shape)
                .overlay { shape.strokeBorder(Calm.link, lineWidth: 2) }
        case .sorted:
            let category = line.line.category
            emoji(category.map { settings.category($0).effectiveEmoji } ?? "🏦",
                  category.map { BlockTint(settings.category(settings.group(of: $0))) } ?? .neutral, shape)
        case .cameIn: emoji("💰", .neutral, shape)
        case .moved: emoji("🔁", .neutral, shape)
        case .other: emoji("➖", .neutral, shape)
        }
    }

    private func emoji(_ emoji: String, _ tint: BlockTint, _ shape: RoundedRectangle) -> some View {
        Text(verbatim: emoji)
            .font(.app(.footnote))
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(tint.surface, in: shape)
    }
}

/// Which account a file is of, when neither the file nor an earlier one says.
private struct FileAccountCard: View {
    let model: ImportController
    let row: ImportFileRow
    let choices: [Account]

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: "Which account is \(row.name) from?")
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            if choices.isEmpty {
                Text("There’s no bank account or card yet. Add one first, then choose the file again.")
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(choices.filter { !$0.isClosed }) { account in
                    Button(account.name) { model.flow.setBatchAccount(account.id, forFile: row.id) }
                }
            }
            .buttonStyle(.calm(.quiet))
        }
        .privacySensitiveInFeedback()
        .calmCard()
    }
}

/// A file: its account, the days it covers and how its first line is read,
/// with the way to change each.
private struct FileCard: View {
    let model: ImportController
    let row: ImportFileRow
    let change: (Int) -> Void
    let showDays: (Int) -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let flow = model.flow
        VStack(alignment: .leading, spacing: Metrics.m) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.accountName ?? row.name)
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: detail)
                        .font(.app(.callout))
                        .foregroundStyle(row.balance?.isProblem == true ? Calm.over : Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                Menu("Change") {
                    Button("Columns…") { change(row.id) }
                    Button("Days…") { showDays(row.id) }.disabled(!row.offersDays)
                    Picker("Account", selection: Binding(get: { row.account }, set: { account in
                        model.flow.setBatchAccount(account, forFile: row.id)
                    })) {
                        ForEach(flow.statementAccountChoices) { Text($0.name).tag(AccountID?.some($0.id)) }
                    }
                    .pickerStyle(.menu)
                    Divider()
                    Button("Leave It Out", role: .destructive) { model.flow.remove(file: row.id) }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Calm.link)
                .personalControl()
                .accessibilityLabel("Change how \(row.name) is read")
            }
            if let line = flow.previews.first(where: { $0.file == row.id })?.preview.statementLines.last {
                Divider()
                Text("Its last line, as it’s read")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                LineOrStack(Text(verbatim: "\(AmountFormat.shortDate(line.date, locale: locale)), \(line.text)")
                                .fixedSize(horizontal: false, vertical: true)
                                .privacySensitiveInFeedback(),
                            AmountText(line.amount, currency: currency, precision: .cents, signed: true),
                            spread: true)
                    .foregroundStyle(Palette.ink)
            }
        }
        .calmCard()
    }

    private var currency: CurrencyCode? { row.account.flatMap { library.library.accounts[$0]?.currency } }

    /// "movimenti.csv, Oct 2026. Remembered from last time."
    private var detail: String {
        var text = [row.accountName == nil ? nil : row.name, row.covers].compactMap(\.self).joined(separator: ", ")
        if let source = row.accountSource { text += ". \(source)." }
        if let balance = row.balance, balance.isProblem { text += " \(balance.text)." }
        return text
    }
}

#Preview("Files from the bank") {
    NavigationStack { FilesScreen() }.previewEnvironment()
}
