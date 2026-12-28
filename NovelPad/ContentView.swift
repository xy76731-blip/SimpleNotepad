import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @State private var rootURL: URL
    @State private var currentURL: URL
    @State private var items: [URL] = []
    @State private var showFolderPicker = false
    @State private var showNewFileAlert = false
    @State private var showNewFolderAlert = false
    @State private var newItemName = ""
    @State private var errorMessage: String?

    private let bookmarkKey = "SavedFolderBookmark"

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        _rootURL = State(initialValue: docs)
        _currentURL = State(initialValue: docs)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 路徑顯示列
                HStack(spacing: 8) {
                    if currentURL != rootURL {
                        Button {
                            goUpOneLevel()
                        } label: {
                            Image(systemName: "arrow.up.left")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    Text(displayPath)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .truncationMode(.head)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(uiColor: .secondarySystemBackground))

                Divider()

                // 檔案與資料夾列表
                if items.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "folder")
                            .font(.system(size: 52))
                            .foregroundColor(.secondary)
                        Text("此資料夾目前是空的")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        HStack(spacing: 12) {
                            Button("新增資料夾") {
                                newItemName = ""
                                showNewFolderAlert = true
                            }
                            .buttonStyle(.bordered)

                            Button("新增 TXT") {
                                newItemName = ""
                                showNewFileAlert = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(items, id: \.self) { url in
                            if isDirectory(url) {
                                Button {
                                    currentURL = url
                                    loadItems()
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "folder.fill")
                                            .foregroundColor(.orange)
                                            .font(.title3)
                                        Text(url.lastPathComponent)
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.vertical, 4)
                                }
                            } else {
                                NavigationLink(destination: EditorView(fileURL: url)) {
                                    HStack(spacing: 12) {
                                        Image(systemName: "doc.text")
                                            .foregroundColor(.blue)
                                            .font(.title3)
                                        Text(url.lastPathComponent)
                                            .lineLimit(1)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }
                        .onDelete(perform: deleteItems)
                    }
                    .listStyle(.plain)
                    .refreshable {
                        loadItems()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(currentURL.lastPathComponent.isEmpty ? "小說記事本" : currentURL.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button {
                            showFolderPicker = true
                        } label: {
                            Label("選擇外部資料夾", systemImage: "folder.badge.gearshape")
                        }
                        Button {
                            useDefaultAppFolder()
                        } label: {
                            Label("回到 App 內建資料夾", systemImage: "house")
                        }
                    } label: {
                        Image(systemName: "folder")
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            newItemName = ""
                            showNewFileAlert = true
                        } label: {
                            Label("新增 TXT 檔案", systemImage: "doc.badge.plus")
                        }
                        Button {
                            newItemName = ""
                            showNewFolderAlert = true
                        } label: {
                            Label("新增資料夾", systemImage: "folder.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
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
                TextField("檔名（免打 .txt）", text: $newItemName)
                Button("建立") { createNewFile() }
                Button("取消", role: .cancel) {}
            }
            .alert("新增資料夾", isPresented: $showNewFolderAlert) {
                TextField("資料夾名稱", text: $newItemName)
                Button("建立") { createNewFolder() }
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
                loadItems()
            }
        }
    }

    private var displayPath: String {
        let rootPath = rootURL.path
        let currPath = currentURL.path
        if currPath == rootPath {
            return "根目錄：\(rootURL.lastPathComponent)"
        }
        let relative = currPath.replacingOccurrences(of: rootPath, with: "")
        return "\(rootURL.lastPathComponent)\(relative)"
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private func goUpOneLevel() {
        let parent = currentURL.deletingLastPathComponent()
        if parent.path.hasPrefix(rootURL.path) {
            currentURL = parent
            loadItems()
        }
    }

    private func useDefaultAppFolder() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        rootURL = docs
        currentURL = docs
        loadItems()
    }

    private func handleFolderSelection(_ url: URL) {
        _ = url.startAccessingSecurityScopedResource()
        saveBookmark(for: url)
        rootURL = url
        currentURL = url
        loadItems()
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
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var isStale = false
        if let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            if url.startAccessingSecurityScopedResource() {
                rootURL = url
                currentURL = url
            }
        }
    }

    private func loadItems() {
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: currentURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            items = contents
                .filter { isDirectory($0) || $0.pathExtension.lowercased() == "txt" }
                .sorted { a, b in
                    let dirA = isDirectory(a)
                    let dirB = isDirectory(b)
                    if dirA != dirB { return dirA && !dirB }
                    return a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
                }
        } catch {
            errorMessage = "無法讀取資料夾：\(error.localizedDescription)\n（建議點左上角選「回到 App 內建資料夾」）"
        }
    }

    private func createNewFile() {
        let trimmed = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let fileName = trimmed.lowercased().hasSuffix(".txt") ? trimmed : "\(trimmed).txt"
        let newURL = currentURL.appendingPathComponent(fileName)

        if !FileManager.default.fileExists(atPath: newURL.path) {
            do {
                try "".write(to: newURL, atomically: true, encoding: .utf8)
                loadItems()
            } catch {
                errorMessage = "建立檔案失敗：\(error.localizedDescription)"
            }
        } else {
            errorMessage = "檔案已存在"
        }
    }

    private func createNewFolder() {
        let trimmed = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let newURL = currentURL.appendingPathComponent(trimmed)

        if !FileManager.default.fileExists(atPath: newURL.path) {
            do {
                try FileManager.default.createDirectory(at: newURL, withIntermediateDirectories: true)
                loadItems()
            } catch {
                errorMessage = "建立資料夾失敗：\(error.localizedDescription)"
            }
        } else {
            errorMessage = "資料夾已存在"
        }
    }

    private func deleteItems(at offsets: IndexSet) {
        for index in offsets {
            let url = items[index]
            try? FileManager.default.removeItem(at: url)
        }
        loadItems()
    }
}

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
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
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
                .font(.system(size: fontSize))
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
                        .onEnded { _ in lastScale = 1.0 }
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
                Button("A-") { fontSize = max(fontSize - 2, 12) }
                Button("A+") { fontSize = min(fontSize + 2, 40) }
            }
        }
        .onAppear { loadFile() }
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
