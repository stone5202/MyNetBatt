# MyNetBatt

<p align="center">
  <strong>繁體中文</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="docs/icon.png" width="128" alt="MyNetBatt app icon">
</p>

MyNetBatt 是一款原生 macOS 選單列系統監控工具，把電池、網路、系統效能、儲存空間與周邊裝置集中在一個介面裡。

> **5.3** 新增手動網路測速（`networkQuality`）、系統熱狀態、記憶體快取檔案、排行 App 快捷操作與活動監視器／系統儲存空間入口、網路連線狀態細分，並支援針對單一小工具或整組分別設定選單列「標準／直條」樣式。
>
> 5.2 新增選單列收進箭頭、有狀況才出現、依外接螢幕或電源自動切換兩組排列與樣式、直條樣式、Wi‑Fi 訊號圖示與六個小視窗快捷鍵；5.2.1 修正充電器瓦數與選單列細節。
>
> 5.1 重新設計懸浮視窗與設定：懸浮視窗新增 GPU，並有四種樣式可選；設定頁重新分類，選單列小工具調整時可以即時預覽；監控中心的側邊欄可以收合。
>
> 5.0 新增螢幕資訊、線材診斷與命名、充電功率與睡眠紀錄；選單列小工具可以自由組合、拖動排列，每一種都有自己的小視窗；支援「捷徑」App，並換上新圖示。
>
> 4.3 新增「Wi‑Fi 自動登入」：醫院、咖啡店等需要按「同意」才能上網的 Wi‑Fi 被踢掉時，在背景自動按下並恢復網路；也能用教學模式示範一次，或在斷線時自動重開 Wi‑Fi。
>
> 4.2 列出充電器的完整供電檔位與 Mac 實際談妥的電壓電流、估算充電路徑電阻，並診斷螢幕有沒有跑在最佳解析度與更新率。
>
> 4.1 新增「連接埠」分頁與選單列的連接埠狀態，說明每個連接埠在傳什麼、跑多快、是誰在限速。
>
> 4.0 是全新設計的版本：監控中心整個重新設計，新增「總覽」首頁、六種桌面小工具、周邊裝置電量、資料夾大小與大型檔案、英文介面與首次啟動導覽。
>
> 目前版本：5.3 · 介面語言：繁體中文、English

各版本的功能更新與修正請參閱 [更新紀錄](CHANGELOG.md) 或 [GitHub Releases](https://github.com/stone5202/MyNetBatt/releases)。更新紀錄也提供[英文版本](CHANGELOG.en.md)。

## 截圖

<p align="center">
  <img src="docs/screenshots/overview.webp" width="90%" alt="MyNetBatt 監控中心的總覽頁">
</p>

<p align="center">
  監控中心：總覽
</p>

<p align="center">
  <img src="docs/screenshots/widget.webp" width="90%" alt="MyNetBatt 的六種桌面小工具">
</p>

<p align="center">
  桌面小工具：電池、數據用量、App 數據用量、儲存空間、Wi‑Fi、周邊電量
</p>

<p align="center">
  <img src="docs/screenshots/network.webp" width="40%" alt="MyNetBatt 網路小視窗">
  &nbsp;
  <img src="docs/screenshots/battery.webp" width="38%" alt="MyNetBatt 電池小視窗">
</p>

<p align="center">
  網路小視窗 · 電池小視窗
</p>

<p align="center">
  <img src="docs/screenshots/monitor.webp" width="90%" alt="MyNetBatt 監控中心的電池頁，含供電細節與充電器與線材卡片">
</p>

<p align="center">
  <img src="docs/screenshots/settings.webp" width="90%" alt="MyNetBatt 設定頁">
</p>

<p align="center">
  電池頁 · 設定
</p>

<p align="center">
  <img src="docs/screenshots/ports.webp" width="62%" alt="MyNetBatt 監控中心的連接埠頁">
  &nbsp;
  <img src="docs/screenshots/ports-popover.webp" width="30%" alt="MyNetBatt 選單列的連接埠小視窗">
</p>

<p align="center">
  連接埠頁 · 連接埠小視窗
</p>

<p align="center">
  <img src="docs/screenshots/displays.webp" width="90%" alt="MyNetBatt 連接埠頁的螢幕次頁">
</p>

<p align="center">
  連接埠頁：螢幕
</p>

<p align="center">
  <img src="docs/screenshots/menubar.webp" width="45%" alt="MyNetBatt 的選單列小工具：網路、合併的 CPU／記憶體／儲存空間、電池">
</p>

<p align="center">
  <img src="docs/screenshots/menu-widgets.webp" width="90%" alt="MyNetBatt 設定頁，選單列小工具的排列、樣式與顯示時機">
</p>

<p align="center">
  選單列小工具：自由組合、拖動排列，也可以有狀況才出現
</p>

<p align="center">
  <img src="docs/screenshots/cpu.webp" width="31%" alt="MyNetBatt CPU 小視窗">
  &nbsp;
  <img src="docs/screenshots/memory.webp" width="31%" alt="MyNetBatt 記憶體小視窗">
  &nbsp;
  <img src="docs/screenshots/storage.webp" width="31%" alt="MyNetBatt 儲存空間小視窗">
</p>

<p align="center">
  CPU 小視窗 · 記憶體小視窗 · 儲存空間小視窗
</p>

<p align="center">
  <img src="docs/screenshots/float.webp" width="90%" alt="MyNetBatt 設定頁的懸浮視窗分類，四種樣式的縮圖">
</p>

<p align="center">
  懸浮視窗：四種樣式，自選顯示項目
</p>

## 開發狀態

MyNetBatt 目前持續開發與維護中，專案完整原始碼以 MIT License 公開，歡迎社群回報問題、提出功能建議或提交 pull request。

- 原生 Swift / SwiftUI macOS 應用程式
- Apple Silicon 為主要開發與測試平台
- 提供可自行建置的 Xcode project
- 包含具簽章驗證與最小權限設計的 Privileged Helper
- 監控資料主要於本機處理與儲存，不包含分析 SDK、廣告 SDK 或使用者追蹤服務

## 功能

- 監控中心的「總覽」頁一次看完電池、網路、系統效能、儲存空間、連線與周邊裝置
- 選單列顯示電池圖示、電量百分比、即時網路速度與流量圖表；網速有六種樣式（兩行、單行、僅上傳、僅下載、合計、速度＋今日用量），流量圖可選面積、上下對稱或長條並可加寬，在設定頁以即時預覽選取
- 六種選單列小工具（網路、CPU、記憶體、儲存空間、電池、連接埠）可以合併成好幾組或各自分開，在設定頁用滑鼠拖動排列
- 小工具可以收進選單列上的箭頭，或只在有狀況時出現（沒有網路、CPU 或記憶體偏高、儲存空間快滿、電量低、連接埠有警告），電池也可以只在使用電池時出現
- 依外接螢幕或電源自動切換兩組小工具，排列、樣式和顯示時機都分開記住
- 直條樣式：直條是用量，數字平常單色、偏高才變色；網路小工具可以顯示 Wi‑Fi 訊號、個人熱點、有線網路、需要登入或沒有網路
- 六種小視窗都能各自設定全域快捷鍵
- 每種小工具都有自己的小視窗：CPU 走勢與最耗 CPU 的 App、記憶體組成與最占記憶體的 App、外接磁碟與資料夾大小；合併的可以在小視窗上方切換
- 電池電量、充電狀態、健康度、循環次數、溫度、功率與充電耗時；48 小時電量圖依電源狀態上色，並標出充電／用電區段
- 接上電源時顯示充電器瓦數、實際輸入功率、系統耗電、充電器電壓電流與轉換損耗
- 充電器與線材診斷：列出充電器宣告的完整供電檔位（包含 PPS 與 EPR 高功率檔位）與 Mac 實際談妥的電壓電流，讀取線材 e‑marker 的額定功率與速度，並指出線材是否限制了充電速度
- 充電路徑電阻估算：依負載變化估算線材、接頭與充電器的整段電阻，以及滿載時路徑上損失的功率
- 充電中顯示大約幾點充滿，並記錄最近 3 或 24 小時的充電功率走勢
- 記錄每次使用電池睡眠的時間長度與耗電量（保留最近 60 次）
- 每天記錄電池健康度與循環次數，可依 30 天、90 天、1 年或全部檢視趨勢與逐日紀錄
- 低電量（可設定多個提醒時機）、充滿、電池高溫、健康度下降、耗電暴增（會指出 CPU 用量最高的 App）、睡眠耗電偏高與周邊裝置低電量通知；提示音可從系統音效挑選
- 周邊裝置電量：妙控鍵盤、滑鼠、觸控板，以及 AirPods（左右耳與充電盒）等藍牙裝置
- 透過受簽章的 Privileged Helper 切換 macOS 低耗電模式；可設定電量降到門檻時自動開啟、接上電源後自動關閉
- 網路上下載速度、平均速度、累計流量、今日每小時用量、介面、區域 IP、閘道、DNS 與公網 IP
- Wi‑Fi 頻道、訊號強度、傳輸率與安全性
- 每個 App 的日、週、月、年網路用量統計（Helper 等附屬程序算在所屬的 App 上，可選擇是否另外列出其他程序），上傳與下載分開計算，並提供歷史長條圖；可暫停記錄
- 即時列出正在使用網路的 App
- Wi‑Fi 自動登入：醫院、咖啡店等公用 Wi‑Fi 被踢掉、要再按「同意／確認」時自動按下並恢復網路；可用教學模式示範一次要按哪裡，連著卻沒網路時自動重開 Wi‑Fi；只處理清單裡的網路和你允許過的登入頁，不代填帳號密碼
- 六種桌面與通知中心小工具：電池、數據用量、App 數據用量、儲存空間、Wi‑Fi、周邊電量，可更換主題色
- 永遠置頂的懸浮視窗，可選橫條、圓環、清單、曲線四種樣式，網速、電量、CPU、GPU、記憶體各自選擇要不要顯示；可用全域快捷鍵開關，背景不透明度可調整
- 可自訂網路與電池小視窗要顯示的區塊
- CPU、GPU、記憶體（含記憶體壓力）、Swap、風扇轉速與儲存空間監控，可退出單一或全部外接磁碟
- 資料夾大小與 100 MB 以上的大型檔案，可在 Finder 中顯示或移到垃圾桶
- 抹黑劉海：產生上緣全黑的桌布，可隨時還原
- 連接埠：每個 USB‑C／MagSafe／HDMI 連接埠正在使用的傳輸方式、實際連線速度與最高速度，判斷是 Mac、線材還是裝置在限速；接了哪些顯示器與 Thunderbolt／USB4 設備，以及線材的類型、速度、額定功率與製造商；可顯示插拔次數、PD 硬體重設與短路偵測等技術細節
- 螢幕：每台螢幕需要與可用的頻寬、連線通道與速率、DSC 壓縮、可選的更新率、HDR 與可變更新率範圍；沒跑到最佳時說明是設定、連線頻寬，還是 USB 資料佔用了影像通道
- 我的線材：替線材取名字，記下使用時間與接上次數，並列出規格、廠商與估計長度
- 外接設備的連線速度與用電；USB‑C 連接埠偵測到液體時警告
- 選單列的連接埠狀態（五種圖示，可顯示充電器輸入功率），線材限速時出現橘點；連接埠插拔通知
- 接上電源時說明為什麼沒在充電：已充滿、充電暫停（充電上限或最佳化電池充電），或接著充電器仍在放電
- 主題（自動／淺色／深色）、玻璃質感與強調色
- 繁體中文與英文介面，可在設定中切換；首次啟動導覽
- 「捷徑」App 動作：取得電池狀態與今日數據用量、打開監控中心、顯示或隱藏懸浮視窗
- 匯出 CSV 與診斷報告
- 睡眠喚醒後自動重新整理監控資料
- 支援登入時自動啟動

## 系統需求

- macOS 26.5 或更新版本
- Apple Silicon Mac（目前專案以 `arm64` 開發與測試）
- Xcode 26 或更新版本

## 從原始碼建置

1. Clone repository：

   ```bash
   git clone https://github.com/stone5202/MyNetBatt.git
   cd MyNetBatt
   ```

2. 使用 Xcode 開啟：

   ```bash
   open MyNetBatt/MyNetBatt.xcodeproj
   ```

3. 在 `MyNetBatt`、`MyNetBattPrivilegedHelper` 與 `MyNetBattWidget` targets 選擇你的 Development Team。
4. 如需使用自己的簽章與 bundle identifier，請同步更新：

   - Xcode project 的 `PRODUCT_BUNDLE_IDENTIFIER` 與 `DEVELOPMENT_TEAM`
   - `MyNetBatt/MyNetBatt/PrivilegedHelperProtocol.swift`
   - `MyNetBatt/PrivilegedHelper/HelperProtocol.swift`
   - 兩份 `WidgetSnapshot.swift` 與兩個 `.entitlements` 裡的 App Group（`<Team ID>.com.stone5202.MyNetBatt`）

5. 選擇 `MyNetBatt` scheme 後 Build & Run。

也可以從命令列建置：

```bash
xcodebuild \
  -project MyNetBatt/MyNetBatt.xcodeproj \
  -scheme MyNetBatt \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  build
```

## Privileged Helper

macOS 的低耗電模式需要管理員權限。MyNetBatt 透過 `SMAppService` 由 macOS 管理內附在 App 中的 helper：第一次啟用時，請在「系統設定 › 一般 › 登入項目與延伸功能」允許 MyNetBatt，之後切換低耗電模式不需要輸入密碼。Helper 會隨 App 一起更新，不會在系統中留下額外檔案。

從 3.2 以前的版本升級時，App 會提示「更新 Helper」，需要輸入一次管理員密碼移除舊的安裝方式。

Helper 只公開讀取及切換低耗電模式的方法，不接受任意 shell command、路徑或參數。主程式與 helper 會互相驗證 signing identifier 與 Team ID。完整設計請參閱 [Privileged Helper 文件](docs/PRIVILEGED_HELPER_SETUP.md)。

## 隱私與網路連線

- 電池歷史、App 網路用量與介面設定儲存在本機 `UserDefaults`。
- MyNetBatt 不包含分析 SDK、廣告 SDK 或使用者追蹤服務。
- 顯示公網 IP 時，程式會向 [`https://api.ipify.org`](https://api.ipify.org) 發出請求；該服務會自然接收到請求來源 IP。
- Wi‑Fi 自動登入會定時向 `http://captive.apple.com` 檢查能不能上網（清單是空的時候只在換網路或醒來時檢查），並讀取公用 Wi‑Fi 的登入頁、送出「同意」（看不懂時在本機打開登入頁按下）；不讀取、不填寫帳號密碼，動作紀錄只存在本機。
- 手動按下「開始測速」時，會呼叫系統內建的 `/usr/bin/networkQuality` 連線測速並產生實際流量；不會在背景自動執行。
- 顯示 Wi‑Fi 名稱需要定位權限（macOS 的規定），只在你主動要求時才會詢問；MyNetBatt 不會記錄或傳送位置。
- 儲存空間掃描只讀取檔案大小，不讀取檔案內容；第一次掃描「桌面」「文件」「下載項目」時會出現 macOS 的存取詢問。
- 其他硬體與系統資訊來自 macOS 內建 API 與命令列工具。

## 專案結構

```text
MyNetBatt/
├── MyNetBatt/                 # 主程式 SwiftUI views 與系統監控
├── PrivilegedHelper/          # 低耗電模式 XPC helper
├── MyNetBattWidget/           # 桌面小工具（WidgetKit extension）
└── MyNetBatt.xcodeproj/       # Xcode project
docs/
├── PRIVILEGED_HELPER_SETUP.md
└── screenshots/               # README application screenshots
```

## Roadmap

目前規劃持續改善下列項目：

- 擴充系統與硬體監控資訊，並改善不同 Apple Silicon 機型的相容性
- 強化網路流量與每個 App／程序的統計與歷史資料呈現
- 增加自動化測試與建置驗證，提高版本更新的可靠性
- 持續檢視 Privileged Helper 的安全邊界、簽章驗證與最小權限設計
- 改善文件、除錯資訊與 issue / pull request 開發流程
- 評估以 AI 輔助程式碼分析、測試、文件與維護工作的開源開發流程

Roadmap 會依 macOS 更新、使用者回饋與實際開發進度調整。若有功能建議，歡迎透過 GitHub issue 討論。

## 參與開發

歡迎提交 issue 或 pull request。送出變更前，請確認：

- 專案能以目前的 `MyNetBatt` scheme 成功建置
- 不提交 `xcuserdata`、`.DS_Store`、DerivedData 或其他本機產物
- 修改 helper 識別碼或簽章規則時，同步更新主程式、helper 與文件

## License

本專案採用 [MIT License](LICENSE)。
