# Artale Cooldown Timer for macOS

一個專為 macOS 設計的簡單冷卻計時器，主要用於遊戲（如楓之谷）中的技能冷卻時間追蹤。此應用程式會監聽全域按鍵事件，並在觸發特定按鍵時自動開始倒數計時。

本專案基於 [MingLin1995/Cooldown-Timer](https://github.com/MingLin1995/Cooldown-Timer) 修改而來。感謝原作者 MingLin1995 開源這個實用的小工具，讓後續可以針對 macOS 相容性與打包流程再做整理。

![App Screenshot](CooldownTimer.jpeg)

### 下載

[下載最新版（GitHub Releases）](https://github.com/tkwang0530/ArtaleCooltimer/releases/latest) · [直接下載 v1.11.0 ZIP](https://github.com/tkwang0530/ArtaleCooltimer/releases/download/v1.11.0/CooldownTimer-1.11.0-macOS-universal.zip)

此版本為 macOS universal app，同時支援 Apple Silicon 與 Intel Mac，最低需求為 macOS 13.0。

### 更新紀錄

#### v1.11.0

- 每個計時器可選擇「到期提醒」，預設關閉。歸零後顯示鈴鐺、深琥珀底及擴散雙圈，按原快捷鍵才會清除提醒並重新倒數。效果跟隨介面縮放，也支援 macOS「減少動態效果」；語音行為不變。
- 「到期提醒」與「循環」互斥，也可以都關閉。設定會隨配置和 JSON 備份保存；不會備份正在顯示的提醒。
- 新增計時器改用彈窗，預設只顯示名稱、快捷鍵和 CD。圖示、備註與歸零選項放在進階設定。
- 設定頁新增可收合的「圖示說明」，依語音提示、倒數歸零和管理分組。

#### v1.10.0

- 設定頁新增配置分頁，可切換、新增、複製、重新命名與刪除。切換會停止舊配置的倒數，改名不會中斷倒數。
- 升級保留原有計時器作為「目前配置」。全新安裝可選「使用內建阿卡伊農」或「從空白開始」。
- 一份 JSON 可備份所有配置、分頁順序、使用中的配置、圖示、備註、語音與共用設定。新版支援匯入舊版的單配置 JSON；舊版不支援新版的多配置 JSON。

#### v1.9.2

- 最後 5 秒改用琥珀色外框與背景，提亮並放大倒數數字。
- 最後 3 秒外框微微呼吸，數字再放大一階。開啟 macOS「減少動態效果」時，保留亮框但不播放動畫。
- 提醒跟隨介面縮放，不會改變卡片大小。倒數結束後恢復就緒樣式，循環項目則依下一輪秒數顯示。

#### v1.9.1

- 移除 Sparkle，修正 v1.9.0 在 ad-hoc 簽章下無法啟動的問題。
- 設定頁可手動檢查更新。自動檢查預設關閉，開啟後在啟動時和每隔 24 小時檢查 GitHub Releases。
- 發現新版會詢問是否前往 GitHub 下載。不會自動安裝或替換 App，略過已知無法啟動的 v1.9.0。

#### v1.9.0（請勿安裝）

- 設定頁新增「檢查更新」與「自動檢查更新」。自動檢查預設關閉；找到新版時會先詢問，不會靜默安裝。
- 安裝更新後由 Sparkle 重新開啟 App，並顯示一次此版本的更新內容。
- 升級保留既有計時器、圖示、備註、語音音量和縮放；設定另存至 Application Support，供讀不到偏好設定時復原。

#### v1.8.0

- 設定頁新增「匯入設定」與「匯出設定」。一份 JSON 即可備份所有計時器，包括隱藏項目、快捷鍵、CD、循環、備註與自訂語音，也會保留介面縮放和語音音量。
- 圖示直接包含在 JSON，不必另外傳送圖片。可將備份匯入另一台使用 v1.8.0 或支援此備份格式的 Mac。
- 匯入前會先驗證檔案，並顯示檔名與計時器數量。確認後才會覆蓋目前設定、停止舊倒數；取消或驗證失敗時不會覆蓋。
- 首次啟動會自動載入「阿卡1」配置，內含 7 個阿卡伊農計時器及其圖示。已有設定的使用者升級時不會被覆蓋。

#### v1.7.0

- 每個計時器可自訂三組語音提醒的剩餘秒數與文案。設定頁將喇叭和齒輪放在同一個外框：左側開關語音，右側編輯、試聽或恢復預設。
- 文案中的 `{名稱}` 會自動帶入計時器名稱，留空可停用該組。預設剩餘 12 秒播報「名稱10秒，名稱10秒」、7 秒播報「名稱5秒」、2 秒播報「名稱出現」。
- 新計時器的語音預設關閉。既有計時器保留原本的語音開關，未自訂的提醒使用新版預設。

#### v1.6.0

- 新增每個計時器的自訂備註。可在設定頁輸入最多 4 個字元，例如 `69%` 或「停補血」，並在卡片底部顯示琥珀色標籤。預設留空，備註會隨計時器儲存。
- 改善鍵盤監聽中斷後的恢復機制，狀態燈會反映監聽狀態，也可點擊燈號手動重連。

#### v1.5.1

- 就緒卡片在原有綠框與「就緒」文字之外，新增淡綠灰底，讓就緒和紅底倒數狀態更容易一眼區分。

#### v1.5.0

- 設定頁新增「語音音量」滑桿，可在 0% 至 100% 間調整，預設為 100%。音量會儲存並套用到所有已開啟語音提醒的計時器。
- 新增「試聽」按鈕，可直接確認音量。調到 0% 時會靜音，各計時器的語音開關設定仍會保留。

#### v1.4.0

- 每個計時器可在設定頁匯入、替換或移除自訂圖示，圖示會隨設定儲存。設定頁的縮圖與預設圖示等大。
- 主視窗放大技能圖示，沒有圖示時顯示技能名稱。就緒改為灰底、細綠框與「就緒」文字，倒數中顯示暗紅底與橘色秒數。卡片、文字、圖示及邊框會跟隨介面縮放。
- 修正 `K` 等字母無法錄製與觸發倒數的問題，支援完整的 `A–Z` 快捷鍵。
- 每個計時器可獨立啟用語音提醒，預設關閉。開啟後以中文女聲讀出剩餘 10 秒、2 秒和歸零提示，循環倒數每輪都會提醒。

#### v1.3.0

- 新增主視窗右上角「鎖定」開關，可暫時停用所有快捷鍵觸發。
- 鎖定時既有倒數會繼續進行，已啟用循環倒數的項目也會照常循環。
- 新增主視窗右上角「重置」按鈕，可一鍵停止全部倒數並回到未觸發狀態。

#### v1.2.0

- 新增個別技能「循環倒數」開關，可在設定頁每列垃圾桶左側點擊 repeat 圖示啟用。
- 啟用循環倒數後，該技能倒數到 0 會自動回到設定的 CD 秒數並繼續倒數。
- 循環倒數設定會儲存，下次開啟 app 仍會保留。
- 舊版已儲存的技能資料相容，未設定過的技能預設為關閉循環倒數。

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
3. 將 ZIP 與 DMG 上傳至同版號的公開 GitHub Release，例如 `v1.9.1`。檢查功能只列出包含帶版號 universal ZIP 或 DMG 的正式發行。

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
