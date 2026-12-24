import Importer
import Model
import SwiftUI

/// Which column of a bank's file is which (UI.md, "Files from the bank"),
/// as a sheet: each with its first value and what it holds, then how days
/// and amounts are written. It changes the import as you go; *Cancel* puts
/// it back.
struct FileColumnsScreen: View {
    let model: ImportController

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    /// The import as the sheet opened it, for *Cancel*.
    @State private var saved: ImportFlow?
    @State private var showsMore = false

    var body: some View {
        let flow = model.flow
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.l) {
                    header(flow)
                    if let problem = flow.problem {
                        StatusBanner(.error, "That doesn’t work for this file", message: problem, personal: .message)
                    }
                    if !flow.ambiguities.isEmpty {
                        VStack(alignment: .leading, spacing: Metrics.m) {
                            ForEach(Array(flow.ambiguities.enumerated()), id: \.offset) { _, ambiguity in
                                ImportAmbiguityRow(model: model, ambiguity: ambiguity)
                            }
                        }
                        .calmCard()
                    }
                    columns(flow)
                    ImportReadingStatusLine(status: flow.readingStatus())
                    formats(flow)
                    if model.remembers {
                        Text(verbatim: FilesWords.remembered(bank: flow.shownFileBank))
                            .font(.app(.callout))
                            .foregroundStyle(Palette.secondaryInk)
                            .privacySensitiveInFeedback(flow.shownFileBank != nil)
                    }
                    Button("More Options…") { showsMore = true }
                        .buttonStyle(.calm(.quiet))
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(Metrics.l)
            }
            .background(Palette.page)
            .navigationTitle("Columns")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .interactiveDismissDisabled()
        .onAppear { if saved == nil { saved = model.flow } }
        .sheet(isPresented: $showsMore) {
            NavigationStack {
                ImportFormatStep(model: model).sheetTitle("More Options") { showsMore = false }
            }
            #if os(macOS)
            .frame(minWidth: 640, idealWidth: 720, minHeight: 600, idealHeight: 700)
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 540, minHeight: 560, idealHeight: 720)
        #endif
    }

    /// Puts the import back as the sheet opened it. The library may have
    /// changed meanwhile, which the import follows again.
    private func cancel() {
        if let saved {
            model.flow = saved
            model.libraryChanged(library.library)
        }
        dismiss()
    }

    private func header(_ flow: ImportFlow) -> some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: [flow.shownFileBank, flow.fileName].compactMap(\.self).joined(separator: ", "))
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Calm.link)
                .privacySensitiveInFeedback()
            Text("Which column is which?")
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func columns(_ flow: ImportFlow) -> some View {
        VStack(alignment: .leading, spacing: Metrics.l) {
            ForEach(flow.columnRows) { row in
                HStack(spacing: Metrics.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: row.title)
                            .font(.app(.body).weight(.semibold))
                            .foregroundStyle(row.use == .ignore ? Palette.secondaryInk : Palette.ink)
                        Text(verbatim: row.samples.first ?? "Empty")
                            .font(.app(.callout))
                            .foregroundStyle(Palette.secondaryInk)
                            .lineLimit(1)
                            .privacySensitiveInFeedback()
                    }
                    Spacer(minLength: Metrics.s)
                    menu(row)
                }
            }
        }
        .calmCard()
    }

    private func menu(_ row: ImportColumnRow) -> some View {
        Menu {
            Picker("Holds", selection: Binding(get: { row.use }, set: { use in
                model.flow.setUse(use, forColumn: row.column)
            })) {
                ForEach(ColumnUse.options(for: .statement), id: \.self) { use in
                    Text(verbatim: FilesWords.column(use)).tag(use)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(verbatim: FilesWords.column(row.use))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.calm(.quiet))
        .opacity(row.use == .ignore ? 0.6 : 1)
        .fixedSize()
        .accessibilityLabel("\(row.title) holds")
        .accessibilityValue(FilesWords.column(row.use))
    }

    // MARK: How they're written

    private func formats(_ flow: ImportFlow) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            format("Days", isGuess: flow.dateAmbiguity != nil) {
                Picker("Days", selection: Binding(get: { model.flow.datePattern },
                                                  set: { model.flow.useDatePattern($0) })) {
                    Text(verbatim: flow.dateDetectedTitle).tag(String?.none)
                    ForEach(flow.datePatternChoices, id: \.self) { pattern in
                        Text(verbatim: ImportChoices.dateExample(of: pattern)).tag(String?.some(pattern))
                    }
                }
            }
            format("Amounts", isGuess: flow.numberAmbiguity != nil) {
                Picker("Amounts", selection: Binding(get: { model.flow.numberStyle },
                                                     set: { model.flow.useNumberStyle($0) })) {
                    Text(verbatim: flow.numberDetectedTitle).tag(ImportNumberFormat?.none)
                    ForEach(flow.numberStyleChoices, id: \.self) { style in
                        Text(verbatim: ImportChoices.numberExample(style)).tag(ImportNumberFormat?.some(style))
                    }
                }
            }
        }
        .calmCard()
    }

    private func format(_ title: LocalizedStringKey, isGuess: Bool,
                        @ViewBuilder picker: () -> some View) -> some View {
        HStack(spacing: Metrics.m) {
            Text(title).foregroundStyle(Palette.ink)
            Spacer(minLength: Metrics.s)
            picker()
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Calm.link)
                .fixedSize()
                .modifier(ImportGuessRing(isShown: isGuess))
        }
        .frame(minHeight: Calm.touchTarget)
    }
}

#Preview("Columns") {
    FileColumnsScreen(model: ImportPreviewData.controller(library: PreviewLibrary.library, step: .file,
                                                          file: .statement))
        .previewEnvironment()
}
