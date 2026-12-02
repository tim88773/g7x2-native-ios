# FlashCam G7 v2.0（Real-ESRGAN AI 強化 ＋ 雙版本：GitHub Pages 網頁版 ＋ 原生 iOS 12MP App）

本次大升級整合了開源超解析模型 **[xinntao/Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN)**（官方輕量級 `realesr-general-x4v3` ＋ DNI 人像降噪融合），並同時提供**兩種運行方式**：

1. **🌐 GitHub Pages 網頁版網址直接運行（免裝 App）**：推上 GitHub 後自動產出 HTTPS 網址，手機瀏覽器與電腦都能直接開來拍照、套林襄／G7x2 濾鏡、並透過 **ONNX Runtime Web（WebGPU / WASM）** 在裝置本機離線跑 Real-ESRGAN AI 修復！
2. **📱 原生 Swift iOS App（`.ipa` 1200 萬畫素直出）**：GitHub Actions 自動轉換並編譯 **Core ML（Apple Neural Engine）版 Real-ESRGAN** 打包進 `FlashCam.ipa`，免 Mac 透過 Sideloadly 裝進 iPhone！

---

## 核心強化功能一覽（網頁版 ＋ iOS 原生版雙同步）

### 1. 基礎構圖與光影調整
- **裁切、旋轉與透視校正**：支援 `原比例 / 1:1 / 3:4 / 4:3 / 4:5 / 9:16 / 16:9` 裁切、90° 旋轉、水平／垂直翻轉、`±45°` 水平線自動無黑角拉正，以及**垂直／水平透視梯形校正**（修正歪斜建築物與廣角變形）。
- **曝光與亮度**：獨立曝光 EV 與亮度控制，精準修正過暗或過曝照片。
- **對比、高光與陰影**：獨立拉開明暗層次，壓低過曝高光、救回暗部細節避免死白或死黑。
- **銳利化與降噪**：獨立細節銳利化與邊緣保護低光源降噪，撫平高 ISO 顆粒同時維持輪廓清晰。

### 2. 局部微調與修復
- **污點／雜物移除**：支援直接在預覽照片上以筆刷塗抹路人、電線、痘痘或灰塵，放開手指／滑鼠即以多尺度邊界推進修補與微紋理融合無縫移除（支援復原與筆刷大小微調）。
- **局部調整／遮罩**：提供**天空、人臉、手繪筆刷、徑向、線性漸層** 5 種遮罩模式（支援反轉遮罩、邊緣羽化與紅區預覽），獨立調整局部亮度、對比、色溫、飽和度與清晰度。
- **人像美顏**：邊緣保護柔焦磨皮（保留眼睛睫毛髮絲質感）、膚色提亮、氣色紅潤，以及自動人臉定位的**自然瘦臉**與**大眼明眸**微調。

### 3. 色彩、風格與一鍵場景
- **✨ 12 組一鍵風格場景（含復古灰階、底片顆粒、暗角與霧感褪色）**：內建 `🎞 復古灰階`、`📷 萊卡銀鹽`、`🌅 黃金日落`、`🌃 賽博霓虹`、`☕ 復古咖啡`、`🌸 櫻花日系`、`🌊 海島清藍`、`🌧 雨天森系`、`🏙 街頭暗調`、`📼 千禧 CCD`、`🖼 寶麗來褪色`、`🎬 王家衛港風`，套用後仍可獨立微調**場景總強度、底片顆粒、電影暗角與復古褪色黑階**，即時相機與修圖工作坊皆支援一鍵切換。
- **白平衡（色溫與色調）**：3500K 冷調至 9500K 暖調與綠／洋紅色調自由還原或營造氛圍。
- **自然飽和度與鮮豔度**：支援膚色保護的 `Vibrance` 自然飽和度與整體 `Saturation` 鮮豔度。
- **8 色獨立 HSL 與濾鏡／預設集**：紅、橙、黃、綠、青、藍、紫、洋紅 8 色獨立微調色相／飽和度／明度；內建 10 組濾鏡預設，並支援儲存完整調色、顆粒暗角與 HSL 配方為自訂預設集。

### 4. 實用 AI 功能
- **一鍵去背與換背景（深度神經網路 ＋ 6x 放大手繪精修）**：
  - 網頁版整合 **Google MediaPipe Multiclass Selfie Segmenter（極速人像 ViT AI，分離頭髮／臉部／膚色／服裝）** 與 **`@imgly/background-removal`（ISNet 髮絲級深度神經網路）**，純瀏覽器本機推論不傳圖至伺服器。
  - iOS 原生整合 Apple Vision 前景實例去背（iOS 17+ 支援任意商品／人像／寵物，iOS 16 自動降級人像分割）。
  - 雙平台皆內建 **1x～6x 畫布縮放平移（雙指捏合／滾輪／按鈕）、懸浮放大鏡、紅區遮罩檢視、邊緣內縮去白邊、柔邊精修筆刷（＋保留主體／－擦除背景／復原重做）**；支援匯出**透明 PNG**、純白電商底、證件藍／紅底、質感灰、粉嫩漸層、**AI 景深虛化**或自訂背景圖。
- **AI 擴圖（生成式填充）**：一鍵外擴 `1.2x / 1.35x / 1.5x` 或直接智慧延伸成 `1:1 / 3:4 / 4:5 / 9:16 / 16:9`，免裁切主體拯救構圖太擠的照片。
- **畫質修復／放大（Real-ESRGAN v3）**：支援 `1x 去糊降噪 / 2x 超清 / 4x 極致超解析`、128×128 分塊無接縫推論、拍後自動 AI 超清與互動式左右拖曳 Before / After 前後對比拉桿。

### 相機與拍攝體驗
- **🌸 前鏡頭螢幕柔光補光環（Screen Ring Flash）**、**Vision 人臉偵測優先對焦測光**、**倒數自拍（`關 / 3s / 10s`）**、**畫幅切換（`3:4 / 1:1 / 9:16`）**、**曝光補償 EV**、**九宮格構圖線**、**長按原圖對比**與**復古 CCD 發光日期戳記**。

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

- `web/`：GitHub Pages 網頁版（`index.html`, `styles.css`, `manifest.json`, `js/filters.js`, `js/editorEngine.js`, `js/bgRemovalAI.js`, `js/realesrgan.js`, `js/app.js`）
- `Sources/`：原生 iOS SwiftUI App（`FlashCamApp.swift`, `ContentView.swift`, `PhotoEnhanceStudioView.swift`, `PhotoEditorEngine.swift`, `CameraManager.swift`, `FilterEngine.swift`, `RealESRGANEngine.swift`）
- `scripts/convert_realesrgan.py`：官方 `xinntao/Real-ESRGAN` 權重下載、DNI 人像降噪混合、自動轉檔為 Core ML (`.mlpackage`) 與 ONNX (`.onnx`) 的轉換腳本
- `.github/workflows/deploy-pages.yml`：自動轉換 ONNX 並發布 GitHub Pages 網址
- `.github/workflows/build-ipa.yml`：自動轉換 Core ML 並編譯打包 `FlashCam.ipa`
