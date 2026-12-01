# FlashCam G7（原生 Swift iOS 1200 萬畫素濾鏡相機）

使用純原生 **SwiftUI + AVFoundation + Core Image（GPU 加速）** 開發，徹底突破網頁相機的畫素與存圖限制：

- **真正 1200 萬畫素原圖直出**：使用 `AVCapturePhotoOutput`，按快門直接拍出 iPhone 原生感測器全解析度（例如 `4032 × 3024`）套好濾鏡的照片。
- **拍完 0 秒自動存進系統相簿**：自動寫入 iPhone「照片」App，不用再跳分享選單。
- **內建林襄完整版 4 層配方**：`林襄完整版`（閃光 30% + 透亮肌 + 質感 + 高清銳化 +30）、`林襄 20%`、`閃光 G12`、`冷白 F2`、`粉嫩 P1`、`原圖`。
- **原生硬體操控**：硬體點擊對焦與測光、硬體閃光燈、雙指捏合變焦、九宮格構圖線、長按對比原圖。

---

## Windows 電腦免 Mac 免費裝進 iPhone 完整教學

### 步驟 1：推送到 GitHub 並下載自動編譯好的 `.ipa`
1. 在 GitHub 建立新專案（例如 `g7x2-native-ios`，設為 **Public** 即可免費使用 GitHub Actions 的 macOS 編譯器）。
2. 將本資料夾推送上去後，點專案上方的 **Actions** 分頁，等約 2～3 分鐘綠燈完成。
3. 點進該次建置，在最下方的 **Artifacts** 下載 `FlashCam-iOS-IPA.zip` 並解壓縮得到 `FlashCam.ipa`。

### 步驟 2：用 Windows 免費工具 Sideloadly 裝進 iPhone
1. 下載並安裝免費工具 [Sideloadly](https://sideloadly.io/)（需搭配安裝 Windows 版 iTunes / Apple 裝置驅動）。
2. 用傳輸線將 iPhone 連接到 Windows 電腦並在手機點「信任此電腦」。
3. 打開 Sideloadly：
   - 把 `FlashCam.ipa` 拖進左側的 IPA 框。
   - 在 **Apple ID** 欄位輸入你的一般免費 Apple ID（無需付費開發者帳號）。
   - 按 **Start**，依提示輸入密碼與雙重驗證碼，約 30 秒就安裝完成了！

### 步驟 3：首次開啟 iPhone 信任設定
1. 在 iPhone 打開 **設定 → 一般 → VPN 與裝置管理** → 點自己的 Apple ID → 按 **「信任」**。
2. 若 iOS 提示需開啟開發者模式：到 **設定 → 隱私權與安全性 → 開發者模式** 開啟並重開機一次。
3. 回到桌面點開 **FlashCam G7**，允許相機與相簿權限，即可開始 1200 萬畫素直出拍照！

> 提醒：免費 Apple ID 簽章有效期為 **7 天**，到期後再連上 Sideloadly（或使用 AltStore 設 Wi-Fi 自動續簽）即可繼續使用。
