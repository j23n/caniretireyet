import CoreImage
import CoreImage.CIFilterBuiltins
import DeviceSync
import SwiftUI

/// Library → Sync & backups → Sync (docs/SYNC.md): whether it's up to date,
/// what two devices changed at once, the devices in sync, adding and removing
/// one, and changing or using the recovery code. The root view also shows it,
/// before anything else, while this device needs setting up: saving the
/// recovery code on the first device, or joining with a code from another one.
struct EncryptedSyncScreen: View {
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    /// The recovery code shown while turning sync on or changing the code.
    @State private var newCode: RecoveryCode?
    @State private var savedCode = false
    @State private var codeText = ""
    @State private var currentCodeText = ""
    @State private var isWorking = false
    /// Recovering, which takes as long as uploading the whole library.
    @State private var recovering: Task<Void, Never>?
    @State private var errorMessage: String?
    @State private var removing: SyncDevice?
    @State private var confirmsRemovingPlainLibrary = false
    @State private var confirmsRestoringOriginal = false
    @State private var confirmsStartingOver = false
    /// The question that's open.
    @State private var question: SyncQuestion?
    /// The note whose two texts show.
    @State private var notes: SyncConflict?

    var body: some View {
        Form {
            switch sync.state {
            case .unavailable:
                Section {
                    Text("iCloud Drive isn't available, so your library is only on this device. You can use the app as usual. "
                        + "To sync, sign in to iCloud and turn on iCloud Drive for this app.")
                        .foregroundStyle(Palette.secondaryInk)
                }
            case .off:
                offSections
            case .catchingUp:
                Section {
                    LabeledContent("Status") { ProgressView() }
                    Text("This device joined and is getting your library. Keep the app open here, and open it on your other device "
                        + "if this takes long.")
                        .foregroundStyle(Palette.secondaryInk)
                }
            case .on:
                onSections
            case .removed:
                Section {
                    Text("This device was removed on another device. Its library stays here as it was.")
                    joinRows(keepingEdits: true)
                } footer: {
                    Text("Joining again brings in what you changed on this device meanwhile.")
                }
                recoverSection
            }
            if let message = errorMessage ?? sync.lastError {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Palette.warning)
                    // Never keep the person out of their library.
                    if sync.setup == .saveRecoveryCode && !sync.isSetupPostponed {
                        Button("Try Again Later") { sync.postponeSetup() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(title)
        .disabled(isWorking)
        .syncQuestionSheet($question)
        .sheet(item: $notes) { SyncNotesSheet(conflict: $0) }
        .safeAreaInset(edge: .bottom) {
            if let recovering {
                HStack(spacing: Metrics.m) {
                    ProgressView()
                    Text("Recovering. This can take a few minutes. Keep the app open.")
                        .font(.app(.subheadline))
                    Spacer(minLength: Metrics.s)
                    Button("Cancel") { recovering.cancel() }
                }
                .padding(Metrics.l)
                .background(.bar)
            }
        }
        .confirmationDialog("Remove \(removing?.name ?? "this device")?", isPresented: removingBinding, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                guard let device = removing else { return }
                run { try await sync.remove(device) }
            }
        } message: {
            Text("It keeps what it has, but gets nothing new, and nothing it changes from now on reaches your other devices.")
        }
        .confirmationDialog("Remove the unencrypted copy?", isPresented: $confirmsRemovingPlainLibrary, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { run { try await sync.removePlainLibrary() } }
        } message: {
            Text("Do this once every device you use has joined. A copy of the files goes to backups/ on this device, and iCloud Drive "
                + "keeps deleted files in Recently Deleted for 30 days.")
        }
        .confirmationDialog("Restore the library from iCloud Drive?", isPresented: $confirmsRestoringOriginal, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { run { try await sync.restoreOriginal() } }
        } message: {
            Text("Your library goes back to how it was before it moved, on all your devices. What you changed since isn't in it. A copy "
                + "of your library as it is now goes to backups first.")
        }
        .confirmationDialog("Start again without the synced library?", isPresented: $confirmsStartingOver, titleVisibility: .visible) {
            Button("Start Again", role: .destructive) { run { await sync.startOver() } }
        } message: {
            Text("Do this only if none of your devices opens your library any more and you lost the recovery code. "
                + (library.phase == .ready ? "The library on this device becomes the one that syncs." : "You start with a new library.")
                + " Devices that still sync the other one don't get it.")
        }
    }

    private var title: LocalizedStringKey {
        switch sync.setup {
        case .saveRecoveryCode: "Save your recovery code"
        case .join: "Add this device"
        case .gettingLibrary: "Getting your library"
        case nil: "Sync"
        }
    }

    private var removingBinding: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    // MARK: Setting up

    @ViewBuilder private var offSections: some View {
        switch sync.setup {
        case .saveRecoveryCode: saveCodeSections
        case .join: joinSections
        case .gettingLibrary, nil:
            Section {
                Text(library.isReadOnly
                    ? "This library is read-only here, so it doesn't sync yet." : "Looking for your library in iCloud…")
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    @ViewBuilder private var saveCodeSections: some View {
        Section {
            Text("Your library syncs between your devices through iCloud. It's encrypted on them first, so only your devices can read "
                + "it. Not even Apple can.")
            if let newCode {
                recoveryCodeRows(newCode)
                Button("Continue") {
                    run {
                        try await sync.setUp(savedCode: newCode)
                        self.newCode = nil
                    }
                }
                .disabled(!savedCode)
            }
        } footer: {
            if library.location?.kind == .iCloud {
                Text("The files in iCloud Drive stay there as they are, so you can always go back to them. Update Last Monday on "
                    + "your other devices too, and add them with a code from this one.")
            } else {
                Text("You can add your other devices afterwards, with a code from this one.")
            }
        }
        .onAppear {
            guard newCode == nil else { return }
            newCode = RecoveryCode()
            savedCode = false
        }
        if sync.hasOtherLibraryInICloud {
            Section {
                Button("Use the Library in iCloud Drive Instead") { run { try await sync.useLibraryInICloud() } }
            } footer: {
                Text("iCloud Drive has another library than the one on this device. Only one of them syncs. A copy of this one goes to "
                    + "backups if you switch.")
            }
        }
    }

    @ViewBuilder private var joinSections: some View {
        Section {
            Text("Your library is on another of your devices. Open Last Monday there, go to Settings, Sync & backups, Sync, "
                + "and choose Add a Device. Then type the code it shows here.")
                .foregroundStyle(Palette.secondaryInk)
            joinRows
        } footer: {
            if library.phase == .ready {
                Text("The library on this device is replaced by the one from there. A copy of its files goes to backups first.")
            }
        }
        if library.phase == .ready && !sync.isSetupPostponed && sync.joiningCode == nil {
            Section {
                Button("Look at This Device's Library") { sync.postponeSetup() }
            } footer: {
                Text("You can change it once this device is added.")
            }
        }
        recoverSection
        Section {
            Button("Start Again…", role: .destructive) { confirmsStartingOver = true }
        } footer: {
            Text("If you have neither another device nor the recovery code.")
        }
    }

    private func recoveryCodeRows(_ code: RecoveryCode) -> some View {
        Group {
            Text("Write down your recovery code and keep it somewhere safe. With it you can open your library if you lose "
                + "every device. Nobody can recover it for you.")
            Text(code.text)
                .font(.app(.body).monospaced())
                .textSelection(.enabled)
                .privacySensitiveInFeedback()
            Toggle("I saved my recovery code", isOn: $savedCode)
        }
    }

    @ViewBuilder private var joinRows: some View { joinRows(keepingEdits: false) }

    /// Joining with a code from another device. `keepingEdits` keeps this
    /// device's library and sends it into the other device's sync as edits.
    @ViewBuilder private func joinRows(keepingEdits: Bool) -> some View {
        if sync.joiningCode != nil {
            switch sync.joinProgress {
            case .confirm(let number):
                LabeledContent("Confirmation number", value: number)
                Text("Your other device shows a number too. Only if it's the same one, confirm it here and approve this device there.")
                    .foregroundStyle(Palette.secondaryInk)
                Button("The Numbers Match") { run { try await sync.confirmJoining() } }
            case .waitingForApproval:
                Text("Now approve this device on your other device.")
                    .foregroundStyle(Palette.secondaryInk)
            case .joined:
                Text("Joined. Bringing your library…")
            default:
                Text("Waiting for your other device…")
                    .foregroundStyle(Palette.secondaryInk)
            }
            Button("Cancel", role: .cancel) { Task { await sync.cancelJoining() } }
        } else {
            TextField("Code from your other device", text: $codeText)
                .autocorrectionDisabled()
            Button(keepingEdits ? "Join, Keeping This Library's Changes" : "Join") {
                let text = codeText
                run { try await sync.join(with: text, keepingEdits: keepingEdits) }
            }
            .disabled(PairingCode(codeText, app: EncryptedLibrary.appID) == nil)
        }
    }

    private var recoverSection: some View {
        Section {
            TextField("Recovery code", text: $currentCodeText)
                .autocorrectionDisabled()
            Button("Recover") {
                let text = currentCodeText
                recovering = run { try await sync.recover(with: text) }
            }
            .disabled(RecoveryCode(currentCodeText) == nil)
            ForEach(sync.recoverySides) { side in
                Button("Go On With \(side.devices.map(\.name).formatted(.list(type: .and)))") {
                    let text = currentCodeText
                    recovering = run { try await sync.recover(with: text, side: side) }
                }
                .privacySensitiveInFeedback()
            }
            if !sync.recoverySides.isEmpty {
                Text("Choose the devices you still have. What the others changed since then isn't kept.")
                    .foregroundStyle(Palette.warning)
            }
            if sync.recoveryIsIncomplete {
                Button("Recover What's There", role: .destructive) {
                    let text = currentCodeText
                    recovering = run { try await sync.recover(with: text, side: sync.recoverySide, acceptingLosses: true) }
                }
                Text("iCloud doesn't show everything your other devices wrote. What's missing now can't be read afterwards.")
                    .foregroundStyle(Palette.warning)
            }
        } header: {
            Text("Lost your other devices?")
        } footer: {
            Text("Your recovery code opens your library on this device. Your other devices are removed from sync. A copy of the "
                + "files on this device goes to backups/ first.")
        }
    }

    // MARK: On

    @ViewBuilder private var onSections: some View {
        Section {
            LabeledContent(sync.isSyncing ? "Syncing…" : sync.lastError == nil ? "Up to date" : "Not up to date") {
                if let synced = sync.lastSynced {
                    Text(synced, format: Calendar.current.isDateInToday(synced)
                        ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute())
                }
            }
            LabeledContent("Stored in", value: sync.isTrial ? "A folder on this Mac" : "iCloud")
            Button("Sync Now") { Task { await sync.syncNow() } }
                .disabled(sync.isSyncing)
            warningRows
            if let other = sync.lastReport?.sync.otherVault {
                Text(other.wins
                    ? "Another of your devices set up its library at the same time as this one, so they don't share one yet. Choose "
                        + "Add a Device on it, and type its code here. Then keep its recovery code: the one from this device no "
                        + "longer works."
                    : "Another of your devices set up its library at the same time as this one, so they don't share one yet. "
                        + "Choose Add a Device here, and type the code there.")
                    .foregroundStyle(Palette.warning)
                if other.wins { joinRows(keepingEdits: true) }
            }
        } header: {
            Text("Your library")
        } footer: {
            Text("Your devices sync by themselves. Everything is encrypted, so only they can read it.")
        }

        ForEach(sync.heldFor) { device in
            Section {
                Text("Is \(device.name) still yours?")
                    .fontWeight(.semibold)
                    .privacySensitiveInFeedback()
                Button("Yes, Keep It") { run { try await sync.trust(device) } }
                Button("No, Remove It", role: .destructive) { removing = device }
            } footer: {
                Text("It was removed on one of your devices, or added by one that was. This device sends no changes until you answer. "
                    + "Your other devices may ask too.")
            }
        }

        if sync.lastReport?.sync.isKeyringDisputed == true {
            Section {
                Text("Your devices disagree about which of them are in sync, because two of them were changed at the same time. "
                    + "Check the list below. Unless you changed the recovery code on two devices, enter it here to settle this.")
                    .foregroundStyle(Palette.warning)
                Button("Keep This List") { run { try await sync.keepThisList() } }
            } footer: {
                Text("If you changed the recovery code on two devices, first add the devices missing from this list again, then "
                    + "choose Keep This List.")
            }
            recoverSection
        }

        reviewSections

        Section {
            ForEach(sync.devices) { device in
                HStack {
                    VStack(alignment: .leading) {
                        Text(device.name + (device.isThisDevice ? " (this device)" : ""))
                            .privacySensitiveInFeedback()
                        if let seen = device.lastSynced {
                            Text(seen, format: .dateTime.day().month().hour().minute())
                                .font(.app(.footnote))
                                .foregroundStyle(Palette.secondaryInk)
                        }
                    }
                    Spacer()
                    if !device.isThisDevice {
                        Button("Remove", role: .destructive) { removing = device }
                            .buttonStyle(.borderless)
                    }
                }
            }
            addDeviceRows
        } header: {
            Text("Devices")
        }

        Section {
            if let newCode {
                recoveryCodeRows(newCode)
                SecureField("Current recovery code", text: $currentCodeText)
                Button("Change Recovery Code") {
                    let current = currentCodeText
                    run {
                        try await sync.changeRecoveryCode(from: current, to: newCode)
                        self.newCode = nil
                        currentCodeText = ""
                    }
                }
                .disabled(!savedCode || RecoveryCode(currentCodeText) == nil)
            } else {
                if let saved = sync.recoveryCodeSavedAt {
                    LabeledContent("Recovery code made") {
                        Text(saved, format: .dateTime.day().month().year())
                    }
                }
                Button("Change Recovery Code…") {
                    newCode = RecoveryCode()
                    savedCode = false
                }
            }
        } header: {
            Text("Recovery code")
        } footer: {
            Text("Changing it needs the current code. The old code then opens nothing new.")
        }

        if sync.watchesPlainLibrary {
            Section {
                Button("Remove the Unencrypted Copy…", role: .destructive) { confirmsRemovingPlainLibrary = true }
                Button("Restore This Library…") { confirmsRestoringOriginal = true }
            } header: {
                Text("Original library in iCloud Drive")
            } footer: {
                Text("It's still there, as it was before it moved, and Apple can read it. Until every device is added, changes that "
                    + "the others make there still come in. Remove it once they all are.")
            }
        }
    }

    /// What two devices changed at once: what the person must choose, and
    /// what's settled.
    @ViewBuilder private var reviewSections: some View {
        let review = sync.review
        if sync.lastChoice != nil {
            Section {
                SyncChoiceBanner()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        if !review.questions.isEmpty {
            Section {
                ForEach(review.questions) { question in
                    SyncQuestionRow(question: question) { self.question = question }
                }
            } header: {
                Text("For you to choose")
            }
        }
        if !review.settled.isEmpty {
            Section {
                ForEach(review.settled) { change in
                    SyncSettledRow(change: change) { notes = $0 }
                }
            } header: {
                Text("Settled for you")
            } footer: {
                Text("Kept here for 30 days."
                    + (review.settled.contains(where: \.affectsNumbers) ? "" : " None of these change your net worth or your plan."))
            }
        }
    }

    /// What sync found that the person should know about.
    @ViewBuilder private var warningRows: some View {
        if let report = sync.lastReport {
            if report.isLibraryMissing {
                Text("The library's files are gone from this device. Nothing was deleted on your other devices.")
                    .foregroundStyle(Palette.warning)
            }
            if !report.unreadableFiles.isEmpty {
                Text("Changes in files that can't be read or sent wait until they're fixed.")
                    .foregroundStyle(Palette.warning)
            }
            if !report.tooLargeFiles.isEmpty {
                Text("Your devices together made too many changes to \(report.tooLargeFiles.formatted(.list(type: .and))), so some may be "
                    + "missing here or on another device. Compare them on each of your devices. Nothing was deleted.")
                    .foregroundStyle(Palette.warning)
                    .privacySensitiveInFeedback()
            }
            if report.sync.isLeftOut {
                Text("Another change to your devices got in the way when this one was added. Open the app on the device that added it. "
                    + "If you no longer have that one, add this device again from another one.")
                    .foregroundStyle(Palette.warning)
            } else if report.sync.isWaitingForKeyring {
                Text("Waiting for iCloud to show a change to your devices.")
                    .foregroundStyle(Palette.secondaryInk)
            }
            if report.sync.needsNewerApp {
                Text("Another of your devices uses a newer version of Last Monday. Update the app here to get its changes.")
                    .foregroundStyle(Palette.warning)
            }
            if !report.sync.rejected.isEmpty {
                Text("Something in the sync folder didn't check out, so it wasn't used. If this stays, remove the device that "
                    + "doesn't sync and add it again.")
                    .foregroundStyle(Palette.warning)
            }
            if !report.missingFrom.isEmpty {
                Text("Some changes from \(report.missingFrom.sorted().formatted(.list(type: .and))) haven't arrived for days. Open the app "
                    + "there, if you still can.")
                    .foregroundStyle(Palette.warning)
                    .privacySensitiveInFeedback()
            }
            if !report.sync.quietDevices.isEmpty {
                let names = sync.devices.filter { report.sync.quietDevices.contains($0.id) }.map(\.name)
                Text("Not synced for two weeks: \(names.formatted(.list(type: .and))). Remove devices you no longer use.")
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        if sync.recoveryCodeChanged {
            Text("The recovery code was changed on another device. One you saved from this device opens nothing new.")
                .foregroundStyle(Palette.warning)
            Button("OK") { run { try await sync.acknowledgeRecoveryCodeChange() } }
        }
    }

    @ViewBuilder private var addDeviceRows: some View {
        if let code = sync.offeredCode {
            if let request = sync.pendingRequest {
                LabeledContent("New device", value: request.name)
                    .privacySensitiveInFeedback()
                LabeledContent("Confirmation number", value: request.confirmation)
                Text("Approve only if the new device shows the same number.")
                    .foregroundStyle(Palette.secondaryInk)
                Button("Approve") { run { try await sync.approve() } }
            } else {
                Text("Open Last Monday on the new device and type this code. It works once, for ten minutes.")
                    .foregroundStyle(Palette.secondaryInk)
                Text(code.text)
                    .font(.app(.title3).monospaced())
                    .textSelection(.enabled)
                    .privacySensitiveInFeedback()
                if let image = QRCode.image(for: code.qrContent) {
                    Image(decorative: image, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 200)
                        .privacySensitiveInFeedback()
                }
            }
            Button("Cancel", role: .cancel) { Task { await sync.cancelOffer() } }
        } else {
            Button("Add a Device…") { sync.offerCode() }
        }
    }

    // MARK: Running

    @discardableResult
    private func run(_ work: @escaping @MainActor () async throws -> Void) -> Task<Void, Never> {
        isWorking = true
        errorMessage = nil
        return Task {
            do { try await work() } catch is CancellationError {} catch {
                errorMessage = EncryptedSyncStore.describe(error)
            }
            isWorking = false
            recovering = nil
        }
    }
}

/// A QR code's picture, drawn by Core Image.
enum QRCode {
    static func image(for text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
