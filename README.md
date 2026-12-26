# Artale Cooldown Timer for macOS

macOS 多計時器工具，適合追蹤 Artale 技能冷卻，也可用於專注、簡報等日常倒數。支援置頂浮窗、可選的全域快捷鍵、語音提醒和 JSON 設定備份。目前只提供 macOS App，不提供網頁版或線上房間。

本專案基於 [MingLin1995/Cooldown-Timer](https://github.com/MingLin1995/Cooldown-Timer) 修改而來。感謝原作者 MingLin1995 開源這個實用的小工具，讓後續可以針對 macOS 相容性與打包流程再做整理。

![App Screenshot](CooldownTimer.jpeg)

### 下載

[下載最新版（GitHub Releases）](https://github.com/tkwang0530/ArtaleCooltimer/releases/latest)

此版本為 macOS universal app，同時支援 Apple Silicon 與 Intel Mac，最低需求為 macOS 13.0。

#### 驗證下載檔

從 GitHub Releases 手動下載和安裝。v2.0.2 與 v2.0.3 為本機建置，附有 `SHA256SUMS.txt`，未附 GitHub Actions 建置來源證明。

將 `SHA256SUMS.txt` 和 DMG、ZIP 放在同一資料夾，執行 `shasum -a 256 -c SHA256SUMS.txt`。只下載一種格式時，可用 `shasum -a 256 <檔名>` 比對對應的那一行。校驗值用來核對檔案，不等同發布者簽章或 Apple 公證。

維護者：自動打包暫停，保留 **Package macOS release** 供日後手動執行。

### 更新紀錄

#### v2.1.3｜修正快捷鍵漏觸發與晚起跑

- 快速按下不同快捷鍵時，App 會逐筆依序處理，不讓後一鍵蓋掉前一鍵。
- App 忙碌時仍以 macOS 記錄的按鍵時間起算；畫面恢復後會顯示正確的剩餘秒數。保留手動鎖定和前景限制。

#### v2.1.2｜修正倒數越數越慢

- 舊版每次刷新固定扣 0.1 秒，漏掉刷新就少扣。新版用到期時間減去現在時間，恢復更新後直接顯示正確秒數。多個計時器共用一次更新，長按快捷鍵不會反覆重計。
- 可在「設定 → 聲音」移除 Kokoro 語音包並保留已合成音檔。找不到對應音檔時使用 macOS 女聲，進階語音提醒會逐句標示。

#### v2.1.1｜在 App 內安裝語音包

在「設定 → 聲音」點「下載並安裝語音包」。畫面會顯示下載、安裝與離線驗證進度。完成後不用重開 App，就能試聽 Kokoro 人聲。首次安裝需要網路及數 GB 的可用空間，不必另外安裝 uv 或開終端機。

一鍵安裝目前支援 Apple Silicon 與 macOS 14 以上；App 本身仍支援 Intel 與 macOS 13，使用 macOS 內建女聲不受影響。

#### v2.1.0｜提醒人聲與三段語速

在「聲音」可以選 Xiaoxiao（預設）、Xiaoyi、Yunxi 或 macOS 內建女聲，以及慢、標準、快三段語速。Kokoro 語音包需先安裝；未安裝或提醒未合成完成時，使用 macOS 內建女聲，不延遲提醒。

仍在使用 v2.1.0 的使用者，可先更新到 v2.1.1 再使用一鍵安裝。安裝會下載 [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M)（Apache 2.0）和本機推論依賴；App 不會把自訂提醒文案上傳。

#### v2.0.3

- 設定頁新增四種大小：標準 100%、舒適 115%、放大 130%、特大 145%。文字、圖示和操作控制項一起縮放，重開 App 後保留選擇。
- 在「浮窗與快捷鍵」內，設定頁與浮窗的大小可分開調整。

#### v2.0.2

- 手動鎖定、關閉全域快捷鍵或切離指定 App 時，會停止鍵盤監聽；既有倒數照常。設定頁可在不使用全域權限的情況下錄製快捷鍵。
- 匯入 JSON 先驗證檔案大小、配置與計時器數量、內嵌圖示，再詢問是否覆蓋。
- 設定頁標示「已停用」和試跑不可用的原因。新增或編輯快捷鍵時，若多個已啟用的計時器共用同一鍵，會列出一起觸發的項目。
- 發行包附 SHA-256 校驗檔，由使用者手動下載、安裝。

#### v2.0.1

- 每列右側新增描邊開關，取代「隱藏」。停用後不顯示於浮窗，快捷鍵和試跑也不會啟動該計時器。重新啟用會保留原本設定；舊版已隱藏的項目會轉為停用。
- 左欄配置和中欄計時器都能拖曳排序，也可用右鍵選單上移或下移。計時器新順序會反映在浮窗，排序不會中斷正在跑的倒數。
- App 圖示換成倒數碼錶。本版不包含開房功能。

#### v2.0.0

- 設定頁改為三欄：左側選配置與共用設定，中間選計時器，右側編輯。窄視窗使用清單與詳細頁切換。
- 保留配置改名、複製與刪除，以及計時器排序、圖示、備註、試跑、循環、到期確認和 JSON 備份。
- 新增計時器只需名稱與時間。未設定快捷鍵時，可從浮窗開始或確認到期；已設定快捷鍵的項目仍按原鍵確認。
- 每個計時器仍可自訂最多三組語音時間點與文案。語音和倒數音同時播放時，各自保持設定的音量，不再自動降音。

[查看 v1.x 完整更新紀錄](docs/changelog-v1.md)

### 這個版本做了什麼

原始專案已經提供完整的冷卻計時器功能。這個版本主要針對「讓更多 Mac 可以直接使用」做調整：

- 將 macOS Deployment Target 從過新的版本設定調整為 macOS 13.0+
- 產出 Apple Silicon 與 Intel Mac 都能使用的 universal app
- 改成不綁定特定 Apple Developer Team 的本機 ad-hoc 簽章
- 新增 `scripts/package-macos.sh`，可一鍵打包 `.app`、`.zip` 與 `.dmg`
- 修正全域按鍵監聽重複啟動、事件 retain、修飾鍵放開重複觸發等穩定性問題
- 調整 SwiftUI `onChange` 寫法以相容 macOS 13
- 補上 bundle 資訊、最低系統版本與權限描述

### 核心功能

- **全域按鍵監聽**: 應用程式在後台運行時也能偵測按鍵
- **視覺化計時**: 觸發技能後，顯示倒數計時與冷卻完成提示
- **自定義技能**: 可新增、編輯、刪除技能，設定對應按鍵與冷卻時間
- **介面縮放**: 可調整介面大小以適應不同螢幕解析度
- **視窗置頂**: 懸浮於遊戲視窗之上

### 常見問題

#### 我按快捷鍵沒反應，要怎麼設定 macOS 權限？

[下載中英文圖解 PDF：macOS 權限設定與疑難排解](docs/ArtaleCoolTimer-macOS-Permissions-FAQ.pdf)

1. 開啟「系統設定」（System Settings）→「隱私權與安全性」（Privacy & Security）。
2. 在「輔助使用」（Accessibility）加入並開啟 Cooldown Timer。
3. 在「輸入監控」（Input Monitoring）也加入並開啟同一份 App。檔名通常是 `CooldownTimer.app`。
4. 從 macOS 選單列的計時器圖示選「結束程式」，再重新開啟 App。確認未鎖定，切到 Finder 按已設定的快捷鍵，看看計時器是否開始倒數。

如果已開啟兩項權限但還是沒反應，先結束 App，在「輔助使用」和「輸入監控」都用「−」移除舊項目，再用「＋」重新加入你現在使用的同一份 App。確認兩個開關都開啟後，重新開啟 App 再測試。移除權限項目不會刪除 App 或計時器。

## 開發與打包

### 發布 App 更新

1. 提高行銷版號和 build number，並更新 `CooldownTimer/WhatsNew.txt`。此檔是升級後首次開啟時顯示的文字。
2. 使用打包腳本產出帶版號的 ZIP 和 DMG。解壓 ZIP 實際開啟 App，確認能啟動並能手動檢查更新。
3. 每版準備一段無聲 Demo GIF 和一張新手宣傳圖 PNG。GIF 示範這版的主要改動；宣傳圖介紹工具用途，並圖解本版重點。檔名分別為 `CooldownTimer-<版本>-demo.gif` 和 `CooldownTimer-<版本>-feature-guide.png`。
4. 將 ZIP、DMG 和兩份宣傳素材上傳至同版號的 GitHub Release。依序在 Release 內文頂部嵌入 GIF 和 PNG，下面保留更新內容。不要只把素材放在附件清單。
5. 發布後開啟該版本的 Release 頁面，確認 GIF 可播放、PNG 可見，且 ZIP 和 DMG 可下載。檢查更新功能只列出含帶版號 universal ZIP 或 DMG 的正式發行。

新版本不需要 Sparkle 清單。下載後手動關閉並替換舊 App，不要刪除偏好資料；替換後重新開啟即可。

### 一鍵打包

需要安裝完整 Xcode。

```sh
./scripts/package-macos.sh
```

打包完成後會產生：

- `dist/CooldownTimer.app`
- `dist/CooldownTimer-<版本>-macOS-universal.zip`
- `dist/CooldownTimer-<版本>-macOS-universal.dmg`
- `CooldownTimer.zip`（保留給上方下載連結使用）

預設使用 ad-hoc 簽章。對外發行可使用 Developer ID Application 憑證及 Apple notarization。

### 版本號管理

Xcode 介面左側點選最上方的專案圖示，然後在 `General` > `Identity` 區塊修改 Version 和 Build

### 應用程式簽章 (Signing)

專案預設不綁定固定 Apple Team，打包腳本會使用 ad-hoc 簽章。如果要使用自己的 Developer ID，可在執行腳本時覆寫：

```sh
CODE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" DEVELOPMENT_TEAM="TEAMID" ./scripts/package-macos.sh
```

### 手動建立獨立應用程式

1. 清理快取 `command + shift + k`
2. 在 Xcode 選擇 `Product` → `Build`
3. 等待打包完成
4. 在 Xcode 選擇 `Product` → `Show Build Folder in Finder` → `Products` → `Release` → `CooldownTimer.app`
5. 將 `CooldownTimer.app` 複製到需要的位置

### 問題排除

#### 每次 Build 完都要重新授權？

這是因為簽章改變或雜湊值變動

**解決方法：**

1. 確保已設定 **Signing Team**
2. 若問題持續，請在終端機執行重置指令：
   tccutil reset Accessibility Ming.CooldownTimer

## Requirements

- macOS 13.0+ (Ventura or later)
- Xcode 16+ (for building)

## License

[MIT](LICENSE)

原始專案同樣採用 MIT License；本版本保留原授權並標示來源。
