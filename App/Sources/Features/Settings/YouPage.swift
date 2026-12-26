import Model
import SwiftUI

/// Settings › You: name, birth date, country, base currency and inflation
/// index, saved in `library.json`.
///
/// Each control writes its own field from its binding's setter, only when
/// you change it (`YouSettings`): opening Settings writes nothing, and a
/// birth date or country that isn't set stays "Not set".
struct YouPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    /// The name as typed; `nil` until the field is edited.
    @State private var typedName: String?
    /// Whether the birth date picker is shown before a date is picked.
    @State private var addsBirthDate = false
    @State private var error: String?

    var body: some View {
        let settings = library.settings
        Form {
            Section {
                FormTextField(title: "Name", text: nameBinding)
                    .onSubmit(saveName)
                birthDate(settings.person?.birthDate)
            } footer: {
                Text("Your plan works out ages from your birth date.")
            }
            Section {
                Picker("Country", selection: residenceBinding) {
                    Text("Not set").tag(CountryCode?.none)
                    ForEach(CountryChoices.common.including(settings.taxResidence), id: \.self) { code in
                        Text(CountryChoices.name(of: code, locale: locale)).tag(Optional(code))
                    }
                }
                Picker("Base currency", selection: currencyBinding) {
                    ForEach(CurrencyChoices.common.including(settings.baseCurrency), id: \.self) { code in
                        Text(CurrencyChoices.name(of: code, locale: locale)).tag(code)
                    }
                }
                Picker("Inflation", selection: inflationBinding) {
                    Text(InflationIndexText.automaticChoice(YouSettings.automaticInflationIndex(in: library.library),
                                                            locale: locale))
                        .tag(IndexID?.none)
                    ForEach(YouSettings.inflationChoices(in: settings, locale: locale), id: \.self) { index in
                        Text(InflationIndexText.choice(index, locale: locale)).tag(Optional(index))
                    }
                }
            } footer: {
                Text(YouSettings.inflationExplanation)
            }
            if let error {
                Text(error).font(.app(.footnote)).foregroundStyle(Palette.critical)
                    .privacySensitiveInFeedback()
            }
        }
        .formStyle(.grouped)
        .navigationTitle("You")
        .disabled(!library.canEdit)
        .onDisappear(perform: saveName)
    }

    /// The date picker once there's a date, or one is being added.
    @ViewBuilder
    private func birthDate(_ date: CalendarDate?) -> some View {
        if date != nil || addsBirthDate {
            DatePicker("Born", selection: birthDateBinding, in: ...Date(), displayedComponents: .date)
                .personalControl()
            if date == nil {
                Text("Not set yet: pick the date to save it.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        } else {
            LabeledContent("Born") {
                Button("Add Your Birth Date") { addsBirthDate = true }
                    .textButtonStyle()
            }
        }
    }

    // MARK: Bindings that write what you change

    private var nameBinding: Binding<String> {
        Binding(get: { typedName ?? library.settings.person?.name ?? "" }, set: { typedName = $0 })
    }

    private var birthDateBinding: Binding<Date> {
        Binding(
            get: { (library.settings.person?.birthDate ?? YouSettings.suggestedBirthDate()).dateValue },
            set: { date in
                let birth = CalendarDate(date, in: .current)
                guard birth != library.settings.person?.birthDate else { return }
                write { YouSettings.setting(birthDate: birth, in: $0) }
            })
    }

    private var currencyBinding: Binding<CurrencyCode> {
        Binding(
            get: { library.settings.baseCurrency },
            set: { code in
                guard code != library.settings.baseCurrency else { return }
                write { settings in
                    var settings = settings
                    settings.baseCurrency = code
                    return settings
                }
            })
    }

    private var residenceBinding: Binding<CountryCode?> {
        Binding(
            get: { library.settings.taxResidence },
            set: { code in
                guard code != library.settings.taxResidence else { return }
                write { settings in
                    var settings = settings
                    settings.taxResidence = code
                    return settings
                }
            })
    }

    private var inflationBinding: Binding<IndexID?> {
        Binding(
            get: { library.settings.inflationIndex },
            set: { index in
                guard index != library.settings.inflationIndex else { return }
                write { YouSettings.setting(inflationIndex: index, in: $0) }
            })
    }

    /// Writes the typed name, if it was edited and differs from the saved one.
    private func saveName() {
        guard let typedName, library.canEdit, YouSettings.isNameChanged(typedName, in: library.settings) else { return }
        write { YouSettings.setting(name: typedName, in: $0) }
    }

    private func write(_ change: (LibrarySettings) -> LibrarySettings) {
        guard library.canEdit else { return }
        do {
            try library.updateSettings { $0 = change($0) }
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

#Preview("You") {
    NavigationStack { YouPage() }.previewEnvironment()
}
