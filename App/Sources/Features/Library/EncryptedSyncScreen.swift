import CoreImage
import CoreImage.CIFilterBuiltins
import DeviceSync
import SwiftUI

/// Library → Sync & backups → Encrypted sync (docs/SYNC.md): turning it on
/// with a recovery code, joining with a code from another device, the
/// devices in sync, adding and removing one, and changing or using the
/// recovery code.
struct EncryptedSyncScreen: View {
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    /// The recovery code shown while turning sync on or changing the code.
    @State private var newCode: RecoveryCode?
    @State private var savedCode = false
    @State private var codeText = ""
    @State private var currentCodeText = ""
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var removing: SyncDevice?
    @State private var confirmsRemovingPlainLibrary = false

    var body: some View {
        Form {
            switch sync.state {
            case .unavailable:
                Section {
                    Text("Encrypted sync needs iCloud Drive. Sign in to iCloud and turn on iCloud Drive for this app.")
                        .foregroundStyle(Palette.secondaryInk)
                }
            case .off:
                offSections
            case .on:
                onSections
            case .removed:
                Section {
                    Text("This device was removed from encrypted sync on another device. Its library stays here as it was.")
                    joinRows
                }
            }
            if let message = errorMessage ?? sync.lastError {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Palette.warning)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Encrypted sync")
        .disabled(isWorking)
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
            Text("Do this once every device you use has joined. iCloud Drive keeps deleted files in Recently Deleted for 30 days.")
        }
    }

    private var removingBinding: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    // MARK: Off

    @ViewBuilder private var offSections: some View {
        if sync.vaultExists || sync.plainLibraryMoved {
            Section {
                Text("Encrypted sync is set up on another of your devices. On that device, open Encrypted sync and choose "
                    + "Add a Device, then type the code it shows here.")
                    .foregroundStyle(Palette.secondaryInk)
                joinRows
            } header: {
                Text("Join")
            } footer: {
                Text("The library on this device is replaced by the one in sync. A copy of its files goes to backups/ first.")
            }
            recoverSection
        } else {
            Section {
                if let newCode {
                    recoveryCodeRows(newCode)
                    Button("Turn On Encrypted Sync") {
                        run { try await sync.turnOn(savedCode: newCode) }
                    }
                    .disabled(!savedCode)
                } else {
                    Text("Your library syncs through iCloud, encrypted on this device so that only your devices can read it. "
                        + "Not even Apple can.")
                    Button("Set Up Encrypted Sync") {
                        newCode = RecoveryCode()
                        savedCode = false
                    }
                }
            } header: {
                Text("Set up")
            } footer: {
                if library.location?.kind == .iCloud {
                    Text("Your library moves out of iCloud Drive's files onto this device, and your other devices join with a code. "
                        + "Until you remove it, the old copy stays in iCloud Drive.")
                }
            }
        }
    }

    private func recoveryCodeRows(_ code: RecoveryCode) -> some View {
        Group {
            Text("Write down your recovery code and keep it somewhere safe. With it you can open your library if you lose "
                + "every device. Nobody can recover it for you.")
            Text(code.text)
                .font(.app(.body).monospaced())
                .textSelection(.enabled)
                .privacySensitive()
            Toggle("I saved my recovery code", isOn: $savedCode)
        }
    }

    @ViewBuilder private var joinRows: some View { joinRows(carryingEdits: false) }

    /// Joining with a code from another device. `carryingEdits` keeps this
    /// device's library and sends it into the other device's sync as edits.
    @ViewBuilder private func joinRows(carryingEdits: Bool) -> some View {
        if sync.joiningCode != nil {
            switch sync.joinProgress {
            case .confirm(let number):
                LabeledContent("Confirmation number", value: number)
                Text("Check that your other device shows the same number, then approve this device there.")
                    .foregroundStyle(Palette.secondaryInk)
            case .joined:
                Text("Joined. Bringing your library…")
            default:
                Text("Waiting for your other device…")
                    .foregroundStyle(Palette.secondaryInk)
            }
            Button("Cancel", role: .cancel) { sync.cancelJoining() }
        } else {
            TextField("Code from your other device", text: $codeText)
                .autocorrectionDisabled()
                .privacySensitive()
            Button(carryingEdits ? "Join, Keeping This Library's Changes" : "Join") {
                let text = codeText
                run { try await sync.join(with: text, carryingEdits: carryingEdits) }
            }
            .disabled(PairingCode(codeText) == nil)
        }
    }

    private var recoverSection: some View {
        Section {
            TextField("Recovery code", text: $currentCodeText)
                .autocorrectionDisabled()
                .privacySensitive()
            Button("Recover") {
                let text = currentCodeText
                run { try await sync.recover(with: text) }
            }
            .disabled(RecoveryCode(currentCodeText) == nil)
        } header: {
            Text("Lost your other devices?")
        } footer: {
            Text("Your recovery code opens your library on this device. Your other devices are removed from sync.")
        }
    }

    // MARK: On

    @ViewBuilder private var onSections: some View {
        Section {
            LabeledContent("Status", value: sync.isSyncing ? "Syncing…" : "On")
            if let synced = sync.lastSynced {
                LabeledContent("Last synced") {
                    Text(synced, format: .dateTime.day().month().hour().minute())
                }
            }
            Button("Sync Now") { Task { await sync.syncNow() } }
                .disabled(sync.isSyncing)
            if let other = sync.lastReport?.otherVault {
                Text(other.wins
                    ? "Another device set up encrypted sync at the same time as this one. If it's yours, choose Add a "
                        + "Device on it, and type its code here. Your recovery code from this device then no longer works."
                    : "Another device set up encrypted sync at the same time as this one. If it's yours, add it from here.")
                    .foregroundStyle(Palette.warning)
                if other.wins { joinRows(carryingEdits: true) }
            }
        }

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

        if !sync.conflicts.isEmpty {
            Section {
                ForEach(Array(sync.conflicts.prefix(20).enumerated()), id: \.offset) { _, conflict in
                    VStack(alignment: .leading) {
                        Text(conflict.path).font(.app(.callout).monospaced())
                        Text(([conflict.path] + conflict.location).joined(separator: " › "))
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .privacySensitiveInFeedback()
                }
            } header: {
                Text("Changed on two devices at once")
            } footer: {
                Text("Every device shows the same value. Check these and change them if they're wrong.")
            }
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
            } header: {
                Text("Old library in iCloud Drive")
            } footer: {
                Text("Until every device has joined, changes made there still come in. Remove it once they all have.")
            }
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
                Text("On the new device, open Encrypted sync and type this code. It works once, for ten minutes.")
                    .foregroundStyle(Palette.secondaryInk)
                Text(code.text)
                    .font(.app(.title3).monospaced())
                    .textSelection(.enabled)
                    .privacySensitive()
                if let image = QRCode.image(for: code.qrContent) {
                    Image(decorative: image, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 200)
                        .privacySensitive()
                }
            }
            Button("Cancel", role: .cancel) { Task { await sync.cancelOffer() } }
        } else {
            Button("Add a Device") { sync.offerCode() }
        }
    }

    // MARK: Running

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        isWorking = true
        errorMessage = nil
        Task {
            do { try await work() } catch {
                errorMessage = EncryptedSyncStore.describe(error)
            }
            isWorking = false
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
