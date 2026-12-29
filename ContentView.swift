import SwiftUI
import UniformTypeIdentifiers
import UIKit

// 單一分頁資料
struct NotepadTab: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var fileURL: URL?
    var text: String
    var savedText: String

    var isModified: Bool {
        text != savedText
    }
}

// 顏色與主題儲存工具（讓設定在重開 App 後依然保留）
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        switch hex.count {
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (255, 255, 255)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }

    func toHex() -> String {
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

// iOS 26 液態玻璃風格按鈕
struct LiquidGlassButtonStyle: ButtonStyle {
    var tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .shadow(color: Color.black.opacity(0.08), radius: 5, x: 0, y: 2)
            )
            .overlay(
                Capsule()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.65),
                                Color.white.opacity(0.15)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct ContentView: View {
    @State private var tabs: [NotepadTab] = [
        NotepadTab(title: "新檔案", fileURL: nil, text: "", savedText: "")
    ]
    @State private var activeTabID: UUID?

    @State private var showOpenPicker = false
    @State private var showSavePicker = false
    @State private var showSettings = false
    @State private var tabPendingClose: NotepadTab?
    @State private var showCloseConfirm = false
    @State private var errorMessage: String?

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    // 主題與顏色設定（自動儲存在 UserDefaults）
    @AppStorage("themeBgHex") private var bgHex: String = "FFFFFF"
    @AppStorage("themeTextHex") private var textHex: String = "1C1C1E"
    @AppStorage("themeButtonHex") private var buttonHex: String = "007AFF"
    @AppStorage("themeBarHex") private var barHex: String = "F2F2F7"

    private var bgColor: Color { Color(hex: bgHex) }
    private var textColor: Color { Color(hex: textHex) }
    private var buttonColor: Color { Color(hex: buttonHex) }
    private var barColor: Color { Color(hex: barHex) }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: - 上方單行控制列（磨砂漸層底色）
            HStack(spacing: 8) {
                // 左側：分頁列
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tabs) { tab in
                            let isSelected = (tab.id == currentTabID)
                            HStack(spacing: 6) {
                                Text(tab.isModified ? "● \(tab.title)" : tab.title)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                    .foregroundColor(isSelected ? buttonColor : textColor.opacity(0.7))
                                    .lineLimit(1)

                                Button {
                                    requestCloseTab(tab)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(textColor.opacity(0.5))
                                        .padding(2)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isSelected ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color.clear))
                            )
                            .overlay(
                                Capsule()
                                    .stroke(isSelected ? buttonColor.opacity(0.45) : textColor.opacity(0.15), lineWidth: 0.8)
                            )
                            .onTapGesture {
                                activeTabID = tab.id
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                // 右側：字數 +（純圖示不顯示文字） 匯出 匯入 設定
                if let index = activeTabIndex {
                    Text("\(tabs[index].text.count) 字")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(textColor.opacity(0.65))
                        .padding(.horizontal, 4)
                }

                // + 建立新檔案（純圖示，不顯示文字）
                Button {
                    createNewTab()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: buttonColor))

                // 匯出（儲存 / 另存新檔）
                Button {
                    saveCurrentTab()
                } label: {
                    Text("匯出")
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: buttonColor))

                // 匯入（瀏覽本機檔案）
                Button {
                    showOpenPicker = true
                } label: {
                    Text("匯入")
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: buttonColor))

                // 設定（調整顏色與主題）
                Button {
                    showSettings = true
                } label: {
                    Text("設定")
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: buttonColor))
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    LinearGradient(
                        colors: [
                            barColor.opacity(0.95),
                            barColor.opacity(0.75)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            )
            .overlay(
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.35),
                                Color.black.opacity(0.06)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 0.6),
                alignment: .bottom
            )

            // MARK: - 磨砂漸層過渡區（讓上方列與下方文字有柔化層次區隔）
            ZStack(alignment: .top) {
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
                        .foregroundColor(textColor)
                        .tint(buttonColor)
                        .padding(.horizontal, 8)
                        .padding(.top, 10)
                        .frame(
                            width: geo.size.width / zoomScale,
                            height: geo.size.height / zoomScale
                        )
                        .scaleEffect(zoomScale, anchor: .topLeading)
                        .scrollContentBackground(.hidden)
                        .background(bgColor)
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
                }

                // 疊在文字區最上緣的磨砂漸層陰影（不擋觸控）
                LinearGradient(
                    colors: [
                        barColor.opacity(0.55),
                        barColor.opacity(0.18),
                        bgColor.opacity(0.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 18)
                .allowsHitTesting(false)
            }
        }
        .background(bgColor)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            if activeTabID == nil {
                activeTabID = tabs.first?.id
            }
        }
        .sheet(isPresented: $showSettings) {
            settingsSheet
        }
        .sheet(isPresented: $showOpenPicker) {
            OpenFilePicker { url in
                openFile(url)
            }
            .ignoresSafeArea()
        }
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
                    if tabPendingClose?.id == tabs[index].id {
                        closeTabImmediately(tabs[index])
                    }
                }
                .ignoresSafeArea()
            }
        }
        .alert("尚未儲存", isPresented: $showCloseConfirm, presenting: tabPendingClose) { tab in
            Button("匯出儲存") {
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

    // MARK: - 設定視窗（主題與顏色）
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section(header: Text("快速主題")) {
                    Button("預設亮白") {
                        applyTheme(bg: "FFFFFF", text: "1C1C1E", btn: "007AFF", bar: "F2F2F7")
                    }
                    Button("護眼米黃") {
                        applyTheme(bg: "FBF5E6", text: "3B3226", btn: "A67C52", bar: "EFE5CE")
                    }
                    Button("夜間深黑") {
                        applyTheme(bg: "121212", text: "E5E5EA", btn: "64D2FF", bar: "1C1C1E")
                    }
                    Button("深藍夜讀") {
                        applyTheme(bg: "0F172A", text: "E2E8F0", btn: "38BDF8", bar: "1E293B")
                    }
                }

                Section(header: Text("自訂顏色")) {
                    ColorPicker("編輯區背景顏色", selection: Binding(
                        get: { bgColor },
                        set: { bgHex = $0.toHex() }
                    ))
                    ColorPicker("文字顏色", selection: Binding(
                        get: { textColor },
                        set: { textHex = $0.toHex() }
                    ))
                    ColorPicker("按鈕文字 / 圖示顏色", selection: Binding(
                        get: { buttonColor },
                        set: { buttonHex = $0.toHex() }
                    ))
                    ColorPicker("上方分頁列背景顏色", selection: Binding(
                        get: { barColor },
                        set: { barHex = $0.toHex() }
                    ))
                }
            }
            .navigationTitle("主題與顏色設定")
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

    private func applyTheme(bg: String, text: String, btn: String, bar: String) {
        bgHex = bg
        textHex = text
        buttonHex = btn
        barHex = bar
    }

    // MARK: - 分頁與檔案操作
    private var currentTabID: UUID? {
        activeTabID ?? tabs.first?.id
    }

    private var activeTabIndex: Int? {
        guard let id = currentTabID else { return nil }
        return tabs.firstIndex(where: { $0.id == id })
    }

    private func createNewTab() {
        let newTab = NotepadTab(title: "新檔案", fileURL: nil, text: "", savedText: "")
        tabs.append(newTab)
        activeTabID = newTab.id
    }

    private func requestCloseTab(_ tab: NotepadTab) {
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
        if tabs.isEmpty {
            createNewTab()
        } else if activeTabID == tab.id {
            activeTabID = tabs.last?.id
        }
    }

    private func openFile(_ url: URL) {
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
