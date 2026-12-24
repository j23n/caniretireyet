import Foundation

/// Reading the files that are chosen or dropped.
extension ImportController {
    /// Starts over with one file, or several bank statements to import
    /// together. A file of several that can't be read is said so; the
    /// others open.
    func open(_ urls: [URL]) async {
        let (files, failures) = await Self.read(urls)
        if let file = files.first, files.count == 1 {
            open(file.data, fileName: file.name)
        } else if !files.isEmpty {
            open(files: files)
        } else if urls.count == 1, let failure = failures.first {
            openFailed(fileName: failure.name, message: failure.message)
            return
        }
        report(failures)
    }

    /// Adds files: bank statements join those listed, and a broker's
    /// transactions are read one file at a time. With nothing open, or
    /// another kind of file, they're opened as `kind` says.
    func add(_ urls: [URL], as kind: ImportFilesKind = .statements) async {
        let (files, failures) = await Self.read(urls)
        if !files.isEmpty {
            if flow.step != .done, let open = flow.filesKind {
                errorMessage = nil
                flow.add(files: files, as: open)
            } else {
                open(files: files)
                if kind == .brokerage, flow.filesKind == .statements { flow.setFilesKind(.brokerage) }
            }
        }
        report(failures)
    }

    /// The files' bytes, and why the others couldn't be read.
    private static func read(_ urls: [URL]) async -> (files: [(name: String, data: Data)],
                                                      failures: [(name: String, message: String)]) {
        var files: [(name: String, data: Data)] = []
        var failures: [(name: String, message: String)] = []
        for url in urls {
            do {
                let data = try await ImportFileReader.read(url)
                files.append((url.lastPathComponent, data))
            } catch {
                failures.append((url.lastPathComponent, error.localizedDescription))
            }
        }
        return (files, failures)
    }

    private func report(_ failures: [(name: String, message: String)]) {
        guard !failures.isEmpty else { return }
        errorMessage = (failures.count == 1 ? "A file couldn't be opened. " : "Some files couldn't be opened. ")
            + failures.map { "\($0.name): \($0.message)" }.joined(separator: " ")
    }
}
