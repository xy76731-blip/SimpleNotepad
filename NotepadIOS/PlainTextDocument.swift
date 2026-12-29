import SwiftUI
import UniformTypeIdentifiers

struct PlainTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText, .text] }
    var text: String

    init(text: String = "") { self.text = text }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let value = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = value
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

final class NoteTab: ObservableObject, Identifiable {
    let id = UUID()
    @Published var title: String
    @Published var text: String
    @Published var isDirty = false
    @Published var fileURL: URL?
    @Published var wrapText = true
    @Published var fontSize: Double = 16

    init(title: String = "未命名", text: String = "", fileURL: URL? = nil) {
        self.title = title
        self.text = text
        self.fileURL = fileURL
    }
}
