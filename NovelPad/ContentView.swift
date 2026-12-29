import SwiftUI
import UniformTypeIdentifiers
import UIKit

// 單一分頁的資料結構
struct NotepadTab: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var fileURL: URL?          // nil 代表尚未存檔的新建檔案
    var text: String
    var savedText: String      // 用來比對是否有未儲存的修改

    var isModified: Bool {
        text != savedText
    }
}

struct ContentView: View {
    @State private var tabs: [NotepadTab] = [
        NotepadTab(title: "未命名", fileURL: nil, text: "", savedText: "")
    ]
    @State private var activeTabID: UUID?

    @State private var showOpenPicker = false
    @State private var showSavePicker = false
    @State private var tabPendingClose: NotepadTab?
    @State private var showCloseConfirm = false
    @State private var errorMessage: String?

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    var body: some View {
        VStack(spacing: 0) {
            // MARK: - 上方分頁列（仿 Windows 記事本）
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tabs) { tab in
                            let isSelected = (tab.id == currentTabID)
                            HStack(spacing: 6) {
                                Text(tab.isModified ? "● \(tab.title)" : tab.title)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                    .lineLimit(1)

                                Button {
                                    requestCloseTab(tab)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.secondary)
                                        .padding(2)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                isSelected
                                    ? Color(uiColor: .systemBackground)
                                    : Color(uiColor: .tertiarySystemFill)
                            )
                            .cornerRadius(6)
                            .onTapGesture {
                                activeTabID = tab.id
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 存檔按鈕（新建的「未命名」會讓你選存放位置）
                Button {
                    saveCurrentTab()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 34, height: 34)
                }

                // 瀏覽本機檔案（下載、我的 iPad、iCloud）
                Button {
                    showOpenPicker = true
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 34, height: 34)
                }

                // 右上角 +（建立新空白分頁，或選擇開啟本機檔案）
                Menu {
                    Button {
                        createNewTab()
                    } label: {
                        Label("建立新檔案", systemImage: "doc.badge.plus")
                    }
                    Button {
                        showOpenPicker = true
                    } label: {
                        Label("瀏覽本機檔案…", systemImage: "folder")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 34, height: 34)
                } primaryAction: {
                    // 直接點一下 + 就建立新空白分頁
                    createNewTab()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(uiColor: .secondarySystemBackground))

            Divider()

            // MARK: - 主編輯區（橫向左右完全滿螢幕）
            if let index = activeTabIndex {
                GeometryReader { geo in
                    TextEditor(text: Binding(
                        get: { tabs[index].text },
                        set: { newValue in
                            tabs[index].text = newValue
                            autoSaveIfLinked(at: index)
                        }
                    ))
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
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                Divider()

                // MARK: - 底部狀態列
                HStack {
                    Text("字數：\(tabs[index].text.count)")
                    Spacer()
                    Text("顯示比例：\(Int(zoomScale * 100))%")
                    Spacer()
                    if tabs[index].fileURL == nil {
                        Text(tabs[index].isModified ? "未儲存（點存檔選擇位置）" : "新檔案")
                            .foregroundColor(.secondary)
                    } else {
                        Text(tabs[index].isModified ? "未儲存" : "已儲存")
                            .foregroundColor(tabs[index].isModified ? .orange : .secondary)
                    }
                }
                .font(.caption2)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color(uiColor: .secondarySystemBackground))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea() // 上下左右完全吃掉安全區域（包含狀態列與底部區域）
        .statusBarHidden(true) // 隱藏上方時間、日期、電量狀態列
        .persistentSystemOverlays(.hidden) // 隱藏下方小白條（那一條槓槓）
        .defersSystemGestures(on: .all) // 防誤觸：需要滑動兩次才會觸發系統離開手勢
        .onAppear {
            if activeTabID == nil {
                activeTabID = tabs.first?.id
            }
        }
        // 瀏覽本機檔案（下載、我的 iPad、iCloud）
        .sheet(isPresented: $showOpenPicker) {
            OpenFilePicker { url in
                openFile(url)
            }
            .ignoresSafeArea()
        }
        // 新檔案「另存新檔」到本機位置
        .sheet(isPresented: $showSavePicker) {
            if let index = activeTabIndex {
                SaveFilePicker(
                    suggestedName: tabs[index].title.hasSuffix(".txt")
                        ? tabs[index].title
                        : "\(tabs[index].title).txt",
                    content: tabs[index].text
                ) { savedURL in
                    tabs[index].fileURL = savedURL
                    tabs[index].title = savedURL.lastPathComponent
                    tabs[index].savedText = tabs[index].text
                    // 如果是因為按下關閉才觸發存檔，存完就自動關掉
                    if tabPendingClose?.id == tabs[index].id {
                        closeTabImmediately(tabs[index])
                    }
                }
                .ignoresSafeArea()
            }
        }
        // 只有在「未儲存」時才詢問是否關閉
        .alert("尚未儲存", isPresented: $showCloseConfirm, presenting: tabPendingClose) { tab in
            Button("儲存") {
                activeTabID = tab.id
                if let url = tab.fileURL {
                    writeTabToFile(tabID: tab.id, url: url)
                    closeTabImmediately(tab)
                } else {
                    showSavePicker = true
                }
            }
            Button("不儲存並關閉", role: .destructive) {
                closeTabImmediately(tab)
            }
            Button("取消", role: .cancel) {
                tabPendingClose = nil
            }
        } message: { tab in
            Text("「\(tab.title)」有尚未儲存的內容，要儲存嗎？")
        }
        .alert("錯誤", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - 輔助屬性
    private var currentTabID: UUID? {
        activeTabID ?? tabs.first?.id
    }

    private var activeTabIndex: Int? {
        guard let id = currentTabID else { return nil }
        return tabs.firstIndex(where: { $0.id == id })
    }

    // MARK: - 分頁與檔案操作
    private func createNewTab() {
        let newTab = NotepadTab(title: "未命名", fileURL: nil, text: "", savedText: "")
        tabs.append(newTab)
        activeTabID = newTab.id
    }

    private func requestCloseTab(_ tab: NotepadTab) {
        // 已存檔（或完全沒修改）→ 直接關掉，不再詢問
        if !tab.isModified {
            closeTabImmediately(tab)
        } else {
            tabPendingClose = tab
            showCloseConfirm = true
        }
    }

    private func closeTabImmediately(_ tab: NotepadTab) {
        tabs.removeAll { $0.id == tab.id }
        tabPendingClose = nil
        // 如果全關光了，自動補一個空白「未命名」（仿 Windows 記事本）
        if tabs.isEmpty {
            createNewTab()
        } else if activeTabID == tab.id {
            activeTabID = tabs.last?.id
        }
    }

    private func openFile(_ url: URL) {
        // 如果已經開著就切換過去
        if let existing = tabs.first(where: { $0.fileURL == url }) {
            activeTabID = existing.id
            return
        }

        _ = url.startAccessingSecurityScopedResource()
        let content: String
        if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
            content = utf8
        } else if let fallback = try? String(contentsOf: url) {
            content = fallback
        } else {
            errorMessage = "無法讀取此檔案，請確認它是純文字檔。"
            return
        }

        let newTab = NotepadTab(
            title: url.lastPathComponent,
            fileURL: url,
            text: content,
            savedText: content
        )
        tabs.append(newTab)
        activeTabID = newTab.id
    }

    private func saveCurrentTab() {
        guard let index = activeTabIndex else { return }
        if let url = tabs[index].fileURL {
            writeTabToFile(tabID: tabs[index].id, url: url)
        } else {
            showSavePicker = true
        }
    }

    private func autoSaveIfLinked(at index: Int) {
        guard let url = tabs[index].fileURL else { return }
        writeTabToFile(tabID: tabs[index].id, url: url)
    }

    private func writeTabToFile(tabID: UUID, url: URL) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        _ = url.startAccessingSecurityScopedResource()
        do {
            try tabs[idx].text.write(to: url, atomically: true, encoding: .utf8)
            tabs[idx].savedText = tabs[idx].text
        } catch {
            errorMessage = "儲存失敗：\(error.localizedDescription)"
        }
    }
}

// MARK: - 瀏覽本機檔案（支援 下載、我的 iPad、iCloud）
struct OpenFilePicker: UIViewControllerRepresentable {
    var onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.plainText, .text, .data],
            asCopy: false
        )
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

// MARK: - 另存新檔到本機任意位置（下載、我的 iPad、iCloud）
struct SaveFilePicker: UIViewControllerRepresentable {
    var suggestedName: String
    var content: String
    var onSave: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(suggestedName)
        try? content.write(to: tempURL, atomically: true, encoding: .utf8)
        let picker = UIDocumentPickerViewController(forExporting: [tempURL], asCopy: true)
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onSave: onSave)
    }

    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onSave: (URL) -> Void
        init(onSave: @escaping (URL) -> Void) { self.onSave = onSave }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onSave(url) }
        }
    }
}
