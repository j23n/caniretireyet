import Importer
import SwiftUI
import UniformTypeIdentifiers

/// Adding files over the whole app: the system's picker, and dropping them
/// anywhere on it.
struct AddingFiles: ViewModifier {
    @Environment(FilesStore.self) private var files
    @Environment(LibraryStore.self) private var library
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        @Bindable var files = files
        content
            .fileImporter(isPresented: $files.isPicking, allowedContentTypes: AddedFileReader.contentTypes,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { files.add(urls) }
            }
            .dropDestination(for: URL.self) { urls, _ in
                let dropped = urls.filter(\.isFileURL)
                guard library.canEdit, !dropped.isEmpty else { return false }
                files.add(dropped)
                return true
            } isTargeted: { isTargeted = $0 && library.canEdit }
            .overlay {
                if isTargeted { DropOverlay() }
            }
    }
}

/// Over the window while files are held over it.
private struct DropOverlay: View {
    var body: some View {
        ZStack {
            Palette.accent.opacity(0.12)
            Rectangle()
                .strokeBorder(Palette.accent, lineWidth: 3)
            Text("Drop to Add Files")
                .font(.app(.title3).weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, Metrics.xl)
                .padding(.vertical, Metrics.m)
                .background(Palette.accent, in: Capsule())
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
