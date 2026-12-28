import SwiftUI
import UniformTypeIdentifiers
import UIKit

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
            ZStack {
                Color(uiColor: .systemBackground)
                    .ignoresSafeArea()

                if folderURL == nil {
                    VStack(spacing: 20) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 64))
                            .foregroundColor(.accentColor)
                        Text("尚未選擇小說資料夾")
                            .font(.title3.bold())
                        Text("請先選擇一個資料夾來存放你的 TXT 小說檔案")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("選擇資料夾") {
                            showFolderPicker = true
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    .padding()
                } else if files.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 56))
                            .foregroundColor(.secondary)
                        Text("此資料夾目前沒有 TXT 檔案")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        Button("新增第一個章節") {
                            newFileName = ""
                            showNewFileAlert = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                } else {
                    List {
                        ForEach(files, id: \.self) { fileURL in
                            NavigationLink(destination: EditorView(fileURL: fileURL)) {
                                HStack(spacing: 12) {
                                    Image(systemName: "doc.text")
                                        .foregroundColor(.blue)
                                        .font(.title3)
                                    Text(fileURL.lastPathComponent)
                                        .font(.body)
                                        .lineLimit(1)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .onDelete(perform: deleteFiles)
                    }
                    .listStyle(.plain)
                    .refreshable {
                        loadFiles()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(folderURL?.lastPathComponent ?? "小說記事本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Label("資料夾", systemImage: "folder")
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
            .sheet(isPresented: $showFolderPicker) {
                FolderPicker { url in
                    handleFolderSelection(url)
                }
                .ignoresSafeArea()
            }
            .alert("新增 TXT 檔案", isPresented: $showNewFileAlert) {
                TextField("檔名（免打 .txt）", text: $newFileName)
                Button("建立") { createNewFile() }
                Button("取消", role: .cancel) {}
            }
            .alert("提示", isPresented: Binding(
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func handleFolderSelection(_ url: URL) {
        if let oldURL = folderURL {
            oldURL.stopAccessingSecurityScopedResource()
        }
        if url.startAccessingSecurityScopedResource() {
            saveBookmark(for: url)
            folderURL = url
            loadFiles()
        } else {
            // 即使 startAccessing 回傳 false，部分本機資料夾仍可直接存取
            folderURL = url
            loadFiles()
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
            _ = url.startAccessingSecurityScopedResource()
            folderURL = url
            loadFiles()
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
                .sorted {
                    $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
                }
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

// MARK: - 穩定的 UIKit 資料夾選擇器
struct FolderPicker: UIViewControllerRepresentable {
    var onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                onPick(url)
            }
        }
    }
}

// MARK: - 編輯器畫面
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemBackground))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
