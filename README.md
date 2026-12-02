# FlashCam G7 v2.0（Real-ESRGAN AI 強化 ＋ 雙版本：GitHub Pages 網頁版 ＋ 原生 iOS 12MP App）

本次大升級整合了開源超解析模型 **[xinntao/Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN)**（官方輕量級 `realesr-general-x4v3` ＋ DNI 人像降噪融合），並同時提供**兩種運行方式**：

1. **🌐 GitHub Pages 網頁版網址直接運行（免裝 App）**：推上 GitHub 後自動產出 HTTPS 網址，手機瀏覽器與電腦都能直接開來拍照、套林襄／G7x2 濾鏡、並透過 **ONNX Runtime Web（WebGPU / WASM）** 在裝置本機離線跑 Real-ESRGAN AI 修復！
2. **📱 原生 Swift iOS App（`.ipa` 1200 萬畫素直出）**：GitHub Actions 自動轉換並編譯 **Core ML（Apple Neural Engine）版 Real-ESRGAN** 打包進 `FlashCam.ipa`，免 Mac 透過 Sideloadly 裝進 iPhone！

---

## 核心強化功能一覽（網頁版 ＋ iOS 原生版雙同步）

- **✨ Real-ESRGAN AI 畫質修復工作坊（1x 去糊降噪 / 2x 超清 / 4x 極致超解析）**
  - 採用 **128×128 分塊 ＋ 16px 重疊去接縫（Tiled Inference）**，避免手機爆記憶體閃退。
  - 支援**相簿匯入舊照／糊照一鍵修復**、**拍後自動 AI 超清**、以及**左右拖曳 Before / After 前後對比拉桿**。
- **💎 人像透亮分層美肌 ＋ 人臉偵測優先對焦測光**
  - 邊緣保護柔膚演算法：柔化膚質顆粒的同時完整保留眼睛、睫毛與髮絲銳利度。
  - iOS 版整合 Apple `Vision` 即時人臉追蹤框與自動人像測光對焦。
- **🌸 前鏡頭螢幕柔光補光環（Screen Ring Flash）**
  - 自拍無硬體閃燈時，拍照瞬間全螢幕亮起「粉嫩柔光」或「冷白補光」，專配林襄／G7x2 閃光濾鏡。
- **🎛 進階相機操控與復古 CCD 日期戳記**
  - 倒數自拍（`關 / 3s / 10s`）、畫幅切換（`3:4 / 1:1 / 9:16`）、曝光補償 EV 滑桿、九宮格構圖線、長按原圖對比、可開關的橘紅發光復古 CCD 日期戳記（`'26  12  02`）。
- **⭐ 自訂濾鏡配方管理**
  - 內建 6 組預設（`林襄完整版`、`林襄 20%`、`閃光 G12`、`冷白 F2`、`粉嫩 P1`、`原圖`），並支援將自己微調的參數存成專屬配方永久保留。

---

## 方法 A：上傳 GitHub 產出網頁網址直接運行（GitHub Pages）

1. 將整個專案推送到你的 GitHub 儲存庫（`main` 分支，建議設為 **Public**）。
2. 在 GitHub 專案頁面點上方 **Settings → Pages**。
3. 在 **Build and deployment → Source** 下拉選單改選 **`GitHub Actions`**。
4. 到上方 **Actions** 分頁，等待 `Deploy Web App to GitHub Pages (with Real-ESRGAN ONNX)` 跑完綠燈（約 2～3 分鐘，會自動從官方下載 `realesr-general-x4v3.pth` 並轉換成網頁版 ONNX 模型一起部署）。
5. 完成後在該 Action 頁面即可看到你的專屬 HTTPS 網址（`https://<你的帳號>.github.io/<專案名稱>/`）！
   - iPhone 用 **Safari** 開啟該網址 → 點底部「分享」→ **「加入主畫面」**，就能全螢幕像原生 App 一樣使用！

---

## 方法 B：Windows 免 Mac 免費安裝原生 iOS 12MP App（`.ipa`）

1. 推送到 GitHub `main` 分支後，點 **Actions** 分頁等待 `Build Unsigned iOS IPA (with Real-ESRGAN CoreML)` 綠燈完成（會自動轉換並嵌入 Apple Neural Engine 版 `RealESRGAN_x4v3.mlmodelc`）。
2. 點進該次建置，在最下方的 **Artifacts** 下載 `FlashCam-iOS-IPA.zip` 解壓縮得到 `FlashCam.ipa`。
3. 用 Windows 免費工具 [Sideloadly](https://sideloadly.io/) 連接 iPhone、拖入 `FlashCam.ipa` 並登入一般免費 Apple ID 按 **Start** 即可安裝。
4. 首次開啟到 iPhone **設定 → 一般 → VPN 與裝置管理** 點「信任」，即可享受 1200 萬畫素直出 ＋ 離線 Apple Neural Engine 版 Real-ESRGAN！

---

## 專案結構

- `web/`：GitHub Pages 網頁版（`index.html`, `styles.css`, `manifest.json`, `js/filters.js`, `js/realesrgan.js`, `js/app.js`）
- `Sources/`：原生 iOS SwiftUI App（`FlashCamApp.swift`, `ContentView.swift`, `PhotoEnhanceStudioView.swift`, `CameraManager.swift`, `FilterEngine.swift`, `RealESRGANEngine.swift`）
- `scripts/convert_realesrgan.py`：官方 `xinntao/Real-ESRGAN` 權重下載、DNI 人像降噪混合、自動轉檔為 Core ML (`.mlpackage`) 與 ONNX (`.onnx`) 的轉換腳本
- `.github/workflows/deploy-pages.yml`：自動轉換 ONNX 並發布 GitHub Pages 網址
- `.github/workflows/build-ipa.yml`：自動轉換 Core ML 並編譯打包 `FlashCam.ipa`
