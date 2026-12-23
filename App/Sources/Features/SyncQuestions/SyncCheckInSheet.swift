import DeviceSync
import Model
import SwiftUI
import Tracker

/// *You checked in on two devices*: the balances that differ side by side,
/// a device's all at once or one by one.
struct SyncCheckInSheet: View {
    let checkIn: CheckInConflict

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    /// The version chosen for each value that isn't the one that counts already.
    @State private var picks: [ValueConflict.ID: Int] = [:]
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        let text = SyncQuestionText(library: library.library, locale: locale)
        SyncSheetLayout(title: "You checked in on two devices", explanation: AmountSentence(text.explanation(checkIn)),
                        errorMessage: errorMessage ?? sync.refusal(for: .checkIn(checkIn))) {
            #if os(macOS)
            table(text)
            #else
            cards(text)
            #endif
        } buttons: {
            if let netWorth { SyncNetWorthRow(title: "Net worth with these", netWorth: netWorth) }
            #if os(macOS)
            HStack {
                Spacer()
                laterButton
                useButton
            }
            #else
            useButton
            laterButton
            #endif
        }
        #if os(macOS)
        .frame(width: 720)
        .frame(minHeight: 420)
        #endif
    }

    private var useButton: some View {
        Button(action: save) { SyncSheetButtonLabel("Use These Balances") }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(isSaving || !library.canEdit)
    }

    private var laterButton: some View {
        Button("Decide Later") { dismiss() }
            .keyboardShortcut(.cancelAction)
    }

    // MARK: iPhone and iPad

    #if !os(macOS)
    @ViewBuilder private func cards(_ text: SyncQuestionText) -> some View {
        let devices = checkIn.devices
        Picker("Use all from one device", selection: allFrom) {
            ForEach(devices) { Text("All From \($0.name)").tag(Optional($0.id)) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .personalControl()
        VStack(alignment: .leading, spacing: Metrics.m) {
            HStack(spacing: Metrics.s) {
                ForEach(devices) { header($0, text).frame(maxWidth: .infinity) }
            }
            ForEach(checkIn.values) { value in
                Divider()
                name(value, text)
                HStack(spacing: Metrics.s) {
                    ForEach(devices) { choice(value, $0, text) }
                }
            }
        }
    }

    /// The device whose values are all chosen, if there's one.
    private var allFrom: Binding<String?> {
        Binding {
            checkIn.devices.first { device in checkIn.values.allSatisfy { isPicked($0, device) } }?.id
        } set: { id in
            if let device = checkIn.devices.first(where: { $0.id == id }) { useAll(from: device) }
        }
    }
    #endif

    // MARK: Mac

    #if os(macOS)
    private func table(_ text: SyncQuestionText) -> some View {
        let devices = checkIn.devices
        return Grid(alignment: .leading, horizontalSpacing: Metrics.m, verticalSpacing: Metrics.m) {
            GridRow(alignment: .top) {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                ForEach(devices) { device in
                    VStack(spacing: Metrics.xs) {
                        header(device, text)
                        Button("Use All") { useAll(from: device) }
                            .buttonStyle(.link)
                    }
                    .frame(maxWidth: .infinity)
                }
                Text("Difference")
                    .foregroundStyle(Palette.secondaryInk)
                    .gridColumnAlignment(.trailing)
            }
            ForEach(checkIn.values) { value in
                Divider()
                GridRow {
                    name(value, text)
                    ForEach(devices) { choice(value, $0, text) }
                    if let difference = difference(value) {
                        AmountText(difference, currency: text.currency(of: value), precision: .cents)
                            .foregroundStyle(Palette.secondaryInk)
                    }
                }
            }
        }
    }

    private func difference(_ value: ValueConflict) -> Decimal? {
        let amounts = value.versions.compactMap(\.value.decimal)
        guard let least = amounts.min(), let most = amounts.max() else { return nil }
        return most - least
    }
    #endif

    // MARK: Parts

    private func header(_ device: CheckInConflict.Device, _ text: SyncQuestionText) -> some View {
        VStack(spacing: 2) {
            Text(device.name)
                .fontWeight(.semibold)
            Text(text.when(device.at))
                .foregroundStyle(Palette.secondaryInk)
        }
        .font(.app(.footnote))
        .privacySensitiveInFeedback()
    }

    private func name(_ value: ValueConflict, _ text: SyncQuestionText) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text.name(value))
                .fontWeight(.semibold)
                .privacySensitiveInFeedback()
            if case .value(let key, let field) = value.subject, field.isBalance, let before = text.previous(key) {
                AmountSentenceText(before)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    /// A device's value of an account, to choose; a dash when it wrote none.
    @ViewBuilder
    private func choice(_ value: ValueConflict, _ device: CheckInConflict.Device, _ text: SyncQuestionText) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        if let index = index(value, device) {
            let isOn = isPicked(value, device)
            Button { picks[value.id] = index } label: {
                AmountSentenceText(text.value(value.versions[index].value, of: value))
                    .fontWeight(isOn ? .bold : .regular)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, Metrics.s)
                    .background(isOn ? Palette.accent.opacity(0.08) : Palette.card, in: shape)
                    .overlay { shape.strokeBorder(isOn ? Palette.accent : Palette.border, lineWidth: 2) }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(device.name))
            .accessibilityAddTraits(isOn ? .isSelected : [])
        } else {
            Text("—")
                .foregroundStyle(Palette.mutedInk)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    // MARK: Choosing

    private func index(_ value: ValueConflict, _ device: CheckInConflict.Device) -> Int? {
        value.versions.firstIndex { $0.writer == device.id }
    }

    private func isPicked(_ value: ValueConflict, _ device: CheckInConflict.Device) -> Bool {
        index(value, device) == picks[value.id, default: 0]
    }

    private func useAll(from device: CheckInConflict.Device) {
        for value in checkIn.values {
            if let index = index(value, device) { picks[value.id] = index }
        }
    }

    private func chosen(_ value: ValueConflict) -> JSONValue { value.versions[picks[value.id, default: 0]].value }

    private var netWorth: Decimal? {
        let changed = checkIn.values.reduce(library.library) { $1.applying(chosen($1), to: $0) ?? $0 }
        return Valuator(library: changed).netWorth(on: library.asOfDate).total
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await sync.choose(.checkIn(checkIn), checkIn.values.map { SyncAnswer($0.conflict, .value(chosen($0))) })
                dismiss()
            } catch {
                errorMessage = EncryptedSyncStore.describe(error)
            }
            isSaving = false
        }
    }
}
