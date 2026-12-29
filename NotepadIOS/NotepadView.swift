
import SwiftUI
import UniformTypeIdentifiers

struct NotepadView: View {
    @State private var tabs: [NoteTab] = [NoteTab()]
    @State private var selectedID: UUID?

    @State private var showOpen = false
    @State private var showSave = false

    @State private var exportDocument = PlainTextDocument()
    @State private var exportName = "筆記.txt"

    @State private var pendingCloseID: UUID?
    @State private var showUnsavedPrompt = false

    @State private var showFind = false
    @State private var searchText = ""
    @State private var replaceText = ""

    @State private var statusMessage = "就緒"

    private var current: NoteTab? {
        tabs.first(where: {
            $0.id == (selectedID ?? tabs.first?.id)
        })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                tabStrip

                Divider()

                if let note = current {
                    TextEditor(
                        text: Binding(
                            get: { note.text },
                            set: {
                                note.text = $0
                                note.isDirty = true
                            }
                        )
                    )
                    .font(.system(
                        size: note.fontSize,
                        design: .monospaced
                    ))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 7)
                    .accessibilityLabel("文字編輯區")
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.text")
                            .font(.largeTitle)
                        Text("沒有開啟的文件")
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Divider()

                statusBar
            }
            .navigationTitle(current?.title ?? "記事本")
            .navigationBarTitleDisplayMode(.inline)

            .toolbar {
                MainNotepadToolbar(
                    onNew: {
                        newTab()
                    },
                    onOpen: {
                        showOpen = true
                    },
                    onSave: {
                        saveCurrent()
                    },
                    onSaveAs: {
                        saveAs()
                    },
                    onFind: {
                        showFind = true
                    },
                    onIncreaseFont: {
                        changeFont(by: 1)
                    },
                    onDecreaseFont: {
                        changeFont(by: -1)
                    },
                    wrapText: Binding(
                        get: {
                            current?.wrapText ?? true
                        },
                        set: {
                            current?.wrapText = $0
                        }
                    )
                )
            }

            .fileImporter(
                isPresented: $showOpen,
                allowedContentTypes: [.plainText, .text],
                allowsMultipleSelection: false,
                onCompletion: openResult
            )

            .fileExporter(
                isPresented: $showSave,
                document: exportDocument,
                contentType: .plainText,
                defaultFilename: exportName.replacingOccurrences(
                    of: ".txt",
                    with: ""
                )
            ) { result in
                switch result {
                case .success(let url):
                    if let note = current {
                        note.fileURL = url
                        note.title = url.deletingPathExtension().lastPathComponent
                        note.isDirty = false
                        statusMessage = "已儲存：\(url.lastPathComponent)"
                    }

                    if let id = pendingCloseID {
                        finishClose(id)
                        pendingCloseID = nil
                    }

                case .failure(let error):
                    statusMessage = "儲存失敗：\(error.localizedDescription)"
                }
            }

            .confirmationDialog(
                "這個檔案尚未儲存。要先儲存變更嗎？",
                isPresented: $showUnsavedPrompt,
                titleVisibility: .visible
            ) {
                Button("儲存") {
                    saveBeforeClose()
                }

                Button("不儲存", role: .destructive) {
                    if let id = pendingCloseID {
                        finishClose(id)
                        pendingCloseID = nil
                    }
                }

                Button("取消", role: .cancel) {
                    pendingCloseID = nil
                }
            }

            .sheet(isPresented: $showFind) {
                findSheet
            }

            .onAppear {
                if selectedID == nil {
                    selectedID = tabs.first?.id
                }
            }
        }
    }

    // MARK: - 分頁列

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tabs) { note in
                    HStack(spacing: 7) {
                        Button {
                            selectedID = note.id
                        } label: {
                            HStack(spacing: 5) {
                                Text(note.title)
                                    .lineLimit(1)

                                if note.isDirty {
                                    Circle()
                                        .fill(Color.secondary)
                                        .frame(width: 6, height: 6)
                                }
                            }
                            .font(.system(
                                size: 13,
                                weight: selectedID == note.id
                                    ? .semibold
                                    : .regular
                            ))
                            .padding(.leading, 10)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)

                        .background(
                            selectedID == note.id
                                ? Color(uiColor: .secondarySystemBackground)
                                : Color.clear
                        )

                        Button {
                            requestClose(note)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(
                                    size: 10,
                                    weight: .semibold
                                ))
                                .padding(.trailing, 9)
                        }
                        .buttonStyle(.plain)
                    }
                    .background(
                        selectedID == note.id
                            ? Color(uiColor: .secondarySystemBackground)
                            : Color(uiColor: .tertiarySystemBackground)
                    )
                    .clipShape(
                        RoundedRectangle(cornerRadius: 8)
                    )
                }

                Button(action: newTab) {
                    Image(systemName: "plus")
                        .font(.system(
                            size: 14,
                            weight: .semibold
                        ))
                        .padding(9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("新增標籤")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .background(Color(uiColor: .systemBackground))
    }

    // MARK: - 狀態列

    private var statusBar: some View {
        HStack {
            Text(statusMessage)
                .lineLimit(1)

            Spacer()

            if let note = current {
                Text("\(note.text.count) 個字")

                Text(note.isDirty ? "未儲存" : "已儲存")
                    .foregroundStyle(
                        note.isDirty ? .orange : .secondary
                    )
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(uiColor: .secondarySystemBackground))
    }

    // MARK: - 尋找與取代

    private var findSheet: some View {
        NavigationStack {
            Form {
                Section("尋找") {
                    TextField(
                        "輸入要尋找的文字",
                        text: $searchText
                    )

                    Button("尋找下一個") {
                        findNext()
                    }
                }

                Section("取代") {
                    TextField(
                        "取代為",
                        text: $replaceText
                    )

                    Button("取代全部") {
                        replaceAll()
                    }
                }
            }
            .navigationTitle("尋找／取代")
            .navigationBarTitleDisplayMode(.inline)

            .toolbar {
                FindSheetToolbar {
                    showFind = false
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - 字體大小

    private func changeFont(by amount: Double) {
        guard let note = current else {
            return
        }

        note.fontSize = min(
            max(note.fontSize + amount, 10),
            36
        )
    }

    // MARK: - 新增分頁

    private func newTab() {
        let note = NoteTab()

        tabs.append(note)
        selectedID = note.id

        statusMessage = "已建立新文件"
    }

    // MARK: - 關閉分頁

    private func requestClose(_ note: NoteTab) {
        if note.isDirty {
            pendingCloseID = note.id
            showUnsavedPrompt = true
        } else {
            finishClose(note.id)
        }
    }

    private func finishClose(_ id: UUID) {
        tabs.removeAll {
            $0.id == id
        }

        if tabs.isEmpty {
            newTab()
        } else if selectedID == id {
            selectedID = tabs.last?.id
        }
    }

    // MARK: - 儲存

    private func saveCurrent() {
        guard let note = current else {
            return
        }

        if let url = note.fileURL {
            do {
                try note.text.write(
                    to: url,
                    atomically: true,
                    encoding: .utf8
                )

                note.isDirty = false
                statusMessage = "已儲存：\(url.lastPathComponent)"

            } catch {
                statusMessage = "儲存失敗：\(error.localizedDescription)"
            }
        } else {
            saveAs()
        }
    }

    // MARK: - 另存新檔

    private func saveAs() {
        guard let note = current else {
            return
        }

        exportDocument = PlainTextDocument(text: note.text)

        exportName = note.title.hasSuffix(".txt")
            ? note.title
            : note.title + ".txt"

        showSave = true
    }

    // MARK: - 關閉前儲存

    private func saveBeforeClose() {
        guard
            let id = pendingCloseID,
            let note = tabs.first(where: { $0.id == id })
        else {
            return
        }

        selectedID = id

        if let url = note.fileURL {
            do {
                try note.text.write(
                    to: url,
                    atomically: true,
                    encoding: .utf8
                )

                note.isDirty = false

                finishClose(id)
                pendingCloseID = nil

            } catch {
                statusMessage = "儲存失敗：\(error.localizedDescription)"
            }
        } else {
            saveAs()
        }
    }

    // MARK: - 開啟檔案

    private func openResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else {
                return
            }

            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            do {
                let text = try String(
                    contentsOf: url,
                    encoding: .utf8
                )

                let note = NoteTab(
                    title: url.deletingPathExtension().lastPathComponent,
                    text: text,
                    fileURL: url
                )

                tabs.append(note)
                selectedID = note.id

                statusMessage = "已開啟：\(url.lastPathComponent)"

            } catch {
                statusMessage = "開啟失敗：\(error.localizedDescription)"
            }

        case .failure(let error):
            statusMessage = "開啟失敗：\(error.localizedDescription)"
        }
    }

    // MARK: - 尋找

    private func findNext() {
        guard
            let note = current,
            !searchText.isEmpty,
            note.text.localizedCaseInsensitiveContains(searchText)
        else {
            statusMessage = "找不到文字"
            return
        }

        statusMessage = "已找到「\(searchText)」"
    }

    // MARK: - 全部取代

    private func replaceAll() {
        guard
            let note = current,
            !searchText.isEmpty
        else {
            return
        }

        let count = note.text.components(
            separatedBy: searchText
        ).count - 1

        note.text = note.text.replacingOccurrences(
            of: searchText,
            with: replaceText,
            options: [.caseInsensitive]
        )

        note.isDirty = true

        statusMessage = "已取代 \(count) 處"
    }
}

// MARK: - 主畫面工具列

private struct MainNotepadToolbar: ToolbarContent {
    let onNew: () -> Void
    let onOpen: () -> Void
    let onSave: () -> Void
    let onSaveAs: () -> Void
    let onFind: () -> Void
    let onIncreaseFont: () -> Void
    let onDecreaseFont: () -> Void

    @Binding var wrapText: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button(
                    "新增",
                    systemImage: "doc.badge.plus",
                    action: onNew
                )

                Button(
                    "開啟…",
                    systemImage: "folder",
                    action: onOpen
                )

                Button(
                    "儲存",
                    systemImage: "square.and.arrow.down",
                    action: onSave
                )

                Button(
                    "另存新檔…",
                    systemImage: "square.and.arrow.down.on.square",
                    action: onSaveAs
                )
            } label: {
                Image(systemName: "line.3.horizontal")
            }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(action: onFind) {
                Image(systemName: "magnifyingglass")
            }

            Menu {
                Button(
                    "放大文字",
                    systemImage: "plus.magnifyingglass",
                    action: onIncreaseFont
                )

                Button(
                    "縮小文字",
                    systemImage: "minus.magnifyingglass",
                    action: onDecreaseFont
                )

                Toggle(
                    "自動換行",
                    isOn: $wrapText
                )
            } label: {
                Image(systemName: "textformat")
            }
        }
    }
}

// MARK: - 尋找畫面工具列

private struct FindSheetToolbar: ToolbarContent {
    let onDone: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("完成", action: onDone)
        }
    }
}
