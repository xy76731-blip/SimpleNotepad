# Notepad iOS

以 SwiftUI 製作的 iPhone / iPad 文字記事本，介面採用 Windows Notepad 的標籤頁操作概念。

## 目前功能
- 多文件標籤頁、新增與關閉
- 未儲存狀態標記；關閉未儲存標籤時提供「儲存／不儲存／取消」
- 開啟 TXT、另存 TXT、儲存已開啟的檔案
- 字體大小調整、字數狀態、尋找與全部取代
- GitHub Actions 自動封裝 IPA（需自行設定 Apple 簽章）

## 本機建置
1. macOS 安裝 Xcode 與 XcodeGen：`brew install xcodegen`
2. 在專案目錄執行：`xcodegen generate`
3. 開啟 `NotepadIOS.xcodeproj`，設定 Signing & Capabilities 的 Team 與 Bundle Identifier。
4. 選擇 iPhone/iPad 或 Generic iOS Device，執行 Archive。

## GitHub 自動建置 IPA
將整個資料夾推送到 GitHub 的 `main` 或 `master` 分支。到 Repository → Settings → Secrets and variables → Actions，新增：

| Secret | 內容 |
|---|---|
| `IOS_CERTIFICATE_P12` | Apple Distribution / Apple Development 憑證 `.p12` 的 Base64 字串 |
| `IOS_CERTIFICATE_PASSWORD` | 匯出 `.p12` 時設定的密碼 |
| `IOS_PROVISIONING_PROFILE` | Ad Hoc provisioning profile 的 Base64 字串 |
| `IOS_TEAM_ID` | Apple Developer Team ID |
| `IOS_BUNDLE_ID` | 必須與 provisioning profile 一致，例如 `com.yourname.Notepad` |

Base64 可在 macOS/Linux 用 `base64 -i 檔案` 產生；Windows PowerShell 可用：

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("certificate.p12"))
```

完成後到 Actions 執行 **Build iOS IPA**，成功時從 workflow 的 Artifacts 下載 `Notepad.ipa`。Ad Hoc 安裝需要把目標裝置 UDID 加入 Apple Developer 裝置清單並重新產生 provisioning profile。此專案不包含 Apple 開發者憑證或付費開發者帳號。

## 注意
這是可繼續擴充的第一版，不是 Windows 原生 Notepad 的逐像素複製。iOS 對檔案存取與關閉 App 的生命週期有系統限制；此版本會在關閉標籤時詢問，並透過 iOS 文件選擇器開啟/匯出檔案。iOS 強制終止 App 時，系統不保證會先執行自訂的關閉確認流程。
