import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @State private var rootURL: URL
    @State private var currentURL: URL
    @State private var items: [URL] = []
    @State private var recentFiles: [URL] = []
    @State private var openTabs: [URL] = []
    @State private var activeTab: URL? = nil

    @State private var showSettings = false
    @State private var showFolderPicker = false
    @State private var showNewFileAlert = false
    @State private var showNewFolderAlert = false
    @State private var shareURL: URL? = nil
    @State private var newItemName = ""
    @State private var errorMessage: String?

    private let bookmarkKey = "SavedFolderBookmark"
    private let recentKey = "RecentOpenedFiles"

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        _rootURL = State(initialValue: docs)
        _currentURL = State(initialValue: docs)
    }

    var body: some View {
        Group {
            if activeTab != nil {
                EditorContainerView(
                    openTabs: $openTabs,
                    activeTab: $activeTab,
                    onGoHome: { activeTab = nil },
                    onCloseTab: { url in closeTab(url) },
                    onShare: { url in shareURL = url }
                )
            } else {
                homeView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
        .sheet(isPresented: $showFolderPicker) {
            FolderPicker { url in
                handleFolderSelection(url)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showSettings) {
            settingsSheet
        }
        .sheet(item: $shareURL) { url in
            ShareSheet(items: [url])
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
            loadRecentFiles()
            loadItems()
        }
    }

    // MARK: - 首頁畫面（改為 plain 滿版列表，橫向不留左右大邊距）
    private var homeView: some View {
        NavigationStack {
            List {
                Section(header: Text("最近開啟過的檔案")) {
                    if recentFiles.isEmpty {
                        Text("尚未開啟過任何 TXT 檔案")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(recentFiles, id: \.self) { url in
                            HStack {
                                Button {
                                    openFile(url)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "clock")
                                            .foregroundColor(.orange)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(url.lastPathComponent)
                                                .foregroundColor(.primary)
                                                .lineLimit(1)
                                            Text(url.deletingLastPathComponent().lastPathComponent)
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                        }
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)

                                Button {
                                    shareURL = url
                                } label: {
                                    Image(systemName: "square.and.arrow.up")
                                        .foregroundColor(.blue)
                                        .padding(.horizontal, 8)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section(header: HStack {
                    if currentURL != rootURL {
                        Button {
                            goUpOneLevel()
                        } label: {
                            Image(systemName: "arrow.up.left")
                        }
                        .padding(.trailing, 4)
                    }
                    Text(displayPath)
                        .lineLimit(1)
                        .truncationMode(.head)
                }) {
                    if items.isEmpty {
                        Text("此資料夾目前是空的")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(items, id: \.self) { url in
                            if isDirectory(url) {
                                Button {
                                    currentURL = url
                                    loadItems()
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "folder.fill")
                                            .foregroundColor(.orange)
                                        Text(url.lastPathComponent)
                                            .foregroundColor(.primary)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            } else {
                                HStack {
                                    Button {
                                        openFile(url)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "doc.text")
                                                .foregroundColor(.blue)
                                            Text(url.lastPathComponent)
                                                .foregroundColor(.primary)
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        shareURL = url
                                    } label: {
                                        Image(systemName: "square.and.arrow.up")
                                            .foregroundColor(.blue)
                                            .padding(.horizontal, 8)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .onDelete(perform: deleteItems)
                    }
                }
            }
            .listStyle(.plain)
            .refreshable {
                loadItems()
            }
            .navigationTitle("小說記事本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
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

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
    }

    // MARK: - 設定視窗
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section(header: Text("程式資料夾設定")) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("目前根目錄")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(rootURL.path)
                            .font(.footnote)
                            .foregroundColor(.primary)
                    }
                    Button {
                        showSettings = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showFolderPicker = true
                        }
                    } label: {
                        Label("變更程式資料夾（如 iCloud 雲端硬碟）", systemImage: "folder.badge.gearshape")
                    }
                    Button {
                        useDefaultAppFolder()
                        showSettings = false
                    } label: {
                        Label("重設為 App 內建資料夾", systemImage: "house")
                    }
                }

                Section(header: Text("紀錄")) {
                    Button(role: .destructive) {
                        recentFiles.removeAll()
                        UserDefaults.standard.removeObject(forKey: recentKey)
                    } label: {
                        Label("清除最近開啟紀錄", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        showSettings = false
                    }
                }
            }
        }
    }

    // MARK: - 檔案與標籤操作
    private func openFile(_ url: URL) {
        if !openTabs.contains(url) {
            openTabs.append(url)
        }
        activeTab = url
        addToRecent(url)
    }

    private func closeTab(_ url: URL) {
        openTabs.removeAll { $0 == url }
        if activeTab == url {
            activeTab = openTabs.last
        }
    }

    private func addToRecent(_ url: URL) {
        recentFiles.removeAll { $0 == url }
        recentFiles.insert(url, at: 0)
        if recentFiles.count > 10 {
            recentFiles = Array(recentFiles.prefix(10))
        }
        UserDefaults.standard.set(recentFiles.map { $0.path }, forKey: recentKey)
    }

    private func loadRecentFiles() {
        if let paths = UserDefaults.standard.stringArray(forKey: recentKey) {
            recentFiles = paths
                .map { URL(fileURLWithPath: $0) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    private var displayPath: String {
        let rootPath = rootURL.path
        let currPath = currentURL.path
        if currPath == rootPath {
            return "資料夾：\(rootURL.lastPathComponent)"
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
            errorMessage = "無法讀取資料夾：\(error.localizedDescription)"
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
                openFile(newURL)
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

// MARK: - 編輯器容器（左右完全滿螢幕、上方標籤列、右上角匯出按鈕）
struct EditorContainerView: View {
    @Binding var openTabs: [URL]
    @Binding var activeTab: URL?
    var onGoHome: () -> Void
    var onCloseTab: (URL) -> Void
    var onShare: (URL) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onGoHome) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 34, height: 34)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(openTabs, id: \.self) { tab in
                            let isSelected = (tab == activeTab)
                            HStack(spacing: 6) {
                                Text(tab.deletingPathExtension().lastPathComponent)
                                    .font(.caption)
                                    .fontWeight(isSelected ? .semibold : .regular)
                                    .lineLimit(1)
                                Button {
                                    onCloseTab(tab)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                isSelected
                                    ? Color(uiColor: .systemBackground)
                                    : Color(uiColor: .tertiarySystemFill)
                            )
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isSelected ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
                            )
                            .onTapGesture {
                                activeTab = tab
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 右上角直接匯出 / 分享目前 TXT 檔案
                if let current = activeTab {
                    Button {
                        onShare(current)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 34, height: 34)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(uiColor: .secondarySystemBackground))

            Divider()

            if let currentURL = activeTab {
                SimpleEditorView(fileURL: currentURL)
                    .id(currentURL)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 純文字編輯器（完全滿版、雙指滑動縮放顯示層面）
struct SimpleEditorView: View {
    let fileURL: URL

    @State private var text: String = ""
    @State private var zoomScale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var isLoaded = false
    @State private var saveStatus = "已儲存"

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                TextEditor(text: $text)
                    .font(.system(size: 18))
                    .padding(.horizontal, 6)
                    .frame(
                        width: geo.size.width / zoomScale,
                        height: geo.size.height / zoomScale
                    )
                    .scaleEffect(zoomScale, anchor: .topLeading)
                    .scrollContentBackground(.hidden)
                    .background(Color(uiColor: .systemBackground))
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                let delta = value / lastScale
                                lastScale = value
                                zoomScale = min(max(zoomScale * delta, 0.7), 2.5)
                            }
                            .onEnded { _ in
                                lastScale = 1.0
                            }
                    )
                    .onChange(of: text) { _ in
                        guard isLoaded else { return }
                        saveFile()
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            Divider()

            HStack {
                Text("字數：\(text.count)")
                Spacer()
                Text("顯示比例：\(Int(zoomScale * 100))%")
                Spacer()
                Text(saveStatus)
                    .foregroundColor(saveStatus == "已儲存" ? .secondary : .red)
            }
            .font(.caption2)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(uiColor: .secondarySystemBackground))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

// MARK: - 系統分享/匯出視窗
extension URL: Identifiable {
    public var id: String { path }
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - UIKit 資料夾選擇器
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
