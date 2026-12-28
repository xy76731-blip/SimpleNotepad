import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var folderURL: URL?
    @State private var files: [URL] = []
    @State private var showFolderPicker = false
    @State private var showNewFileAlert = false
    @State private var newFileName = ""
    @State private var errorMessage: String?

    private let bookmarkKey = "SavedFolderBookmark"

    var body: some View {
        NavigationStack {
            Group {
                if folderURL == nil {
                    VStack(spacing: 20) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        Text("尚未選擇小說資料夾")
                            .font(.headline)
                        Button("選擇資料夾") {
                            showFolderPicker = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                } else {
                    List {
                        ForEach(files, id: \.self) { fileURL in
                            NavigationLink(destination: EditorView(fileURL: fileURL)) {
                                HStack {
                                    Image(systemName: "doc.text")
                                        .foregroundColor(.blue)
                                    Text(fileURL.lastPathComponent)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .onDelete(perform: deleteFiles)
                    }
                    .refreshable {
                        loadFiles()
                    }
                }
            }
            .navigationTitle(folderURL?.lastPathComponent ?? "小說記事本")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Image(systemName: "folder")
                    }
                }
                if folderURL != nil {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            newFileName = ""
                            showNewFileAlert = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
            }
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                handleFolderSelection(result)
            }
            .alert("新增 TXT 檔案", isPresented: $showNewFileAlert) {
                TextField("檔名（免打 .txt）", text: $newFileName)
                Button("建立") { createNewFile() }
                Button("取消", role: .cancel) {}
            }
            .alert("錯誤", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear {
                restoreFolderBookmark()
            }
        }
    }

    private func handleFolderSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            if url.startAccessingSecurityScopedResource() {
                saveBookmark(for: url)
                folderURL = url
                loadFiles()
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func saveBookmark(for url: URL) {
        if let data = try? url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        }
    }

    private func restoreFolderBookmark() {
        guard folderURL == nil,
              let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var isStale = false
        if let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            if url.startAccessingSecurityScopedResource() {
                folderURL = url
                loadFiles()
            }
        }
    }

    private func loadFiles() {
        guard let folderURL = folderURL else { return }
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            files = contents
                .filter { $0.pathExtension.lowercased() == "txt" }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        } catch {
            errorMessage = "無法讀取資料夾：\(error.localizedDescription)"
        }
    }

    private func createNewFile() {
        guard let folderURL = folderURL else { return }
        let trimmed = newFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let fileName = trimmed.lowercased().hasSuffix(".txt") ? trimmed : "\(trimmed).txt"
        let newURL = folderURL.appendingPathComponent(fileName)

        if !FileManager.default.fileExists(atPath: newURL.path) {
            do {
                try "".write(to: newURL, atomically: true, encoding: .utf8)
                loadFiles()
            } catch {
                errorMessage = "建立失敗：\(error.localizedDescription)"
            }
        } else {
            errorMessage = "檔案已存在"
        }
    }

    private func deleteFiles(at offsets: IndexSet) {
        for index in offsets {
            let url = files[index]
            try? FileManager.default.removeItem(at: url)
        }
        loadFiles()
    }
}

struct EditorView: View {
    let fileURL: URL

    @State private var text: String = ""
    @State private var fontSize: CGFloat = 18
    @State private var lastScale: CGFloat = 1.0
    @State private var isLoaded = false
    @State private var saveStatus = "已儲存"

    var body: some View {
        VStack(spacing: 0) {
            TextEditor(text: $text)
                .font(.system(size: fontSize, design: .default))
                .padding(.horizontal, 8)
                .scrollContentBackground(.hidden)
                .background(Color(uiColor: .systemBackground))
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            let delta = value / lastScale
                            lastScale = value
                            fontSize = min(max(fontSize * delta, 12), 40)
                        }
                        .onEnded { _ in
                            lastScale = 1.0
                        }
                )
                .onChange(of: text) { _ in
                    guard isLoaded else { return }
                    saveFile()
                }

            Divider()

            // 底部狀態列（仿 Windows 記事本）
            HStack {
                Text("字數：\(text.count)")
                Spacer()
                Text("字級：\(Int(fontSize))")
                Spacer()
                Text(saveStatus)
                    .foregroundColor(saveStatus == "已儲存" ? .secondary : .red)
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(uiColor: .secondarySystemBackground))
        }
        .navigationTitle(fileURL.deletingPathExtension().lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button("A-") {
                    fontSize = max(fontSize - 2, 12)
                }
                Button("A+") {
                    fontSize = min(fontSize + 2, 40)
                }
            }
        }
        .onAppear {
            loadFile()
        }
    }

    private func loadFile() {
        if let content = try? String(contentsOf: fileURL, encoding: .utf8) {
            text = content
        } else if let content = try? String(contentsOf: fileURL) {
            text = content
        }
        isLoaded = true
    }

    private func saveFile() {
        do {
            try text.write(to: fileURL, atomically: true, encoding: .utf8)
            saveStatus = "已儲存"
        } catch {
            saveStatus = "儲存失敗"
        }
    }
}
