# 健口動一動 Kenkou App

> 長者日常保健訓練 App：提升口腔機能 × 延緩認知退化

健口動一動是一個開源的長者照護 App，希望把原本零散、容易忘記、難以堅持的日常保健訓練，變成一件**容易開始、有溫度、有陪伴，而且每天都做得到**的事情。

本專案源自 **2026 台灣未來際黑客松** 的 prototype，開發過程記錄在 **iThome 鐵人賽「Build on Google AI」** 系列文章（共 30 篇，見下方「[開發紀錄](#開發紀錄ithome-鐵人賽)」）。

> **版本 0.5.0，對應鐵人賽 Day 1～30。** 這是文章實際做到的進度；這個 repo 不含任何金鑰與 Firebase 專案設定，重現步驟可以參考下方的「[自行架設](#自行架設)」。

### 📱 下載

健口動一動 1.0.0 版已在台灣 App Store 上架（iPhone、iPad，免費），畫面和部分功能與 0.5.0 版本不同。

<a href="https://apps.apple.com/tw/app/id6835687756"><img src="docs/images/app-store-qr.png" alt="App Store 下載健口動一動的 QR code" width="150"></a>

[在 App Store 查看健口動一動](https://apps.apple.com/tw/app/id6835687756)

---

## 為什麼做這個 App

台灣已邁入超高齡社會，65 歲以上人口占總人口 20.06%。依全國社區失智症流行病學調查，65 歲以上長者失智症盛行率為 7.99%，推估 2025 年 65 歲以上失智人口約 37 萬人，**大約每 12 位長者就有 1 位是失智症患者**，且比例持續攀升。

**認知方面**：阿茲海默症等常見的神經退化型失智症目前無法根治，治療目標是改善症狀、延緩退化、提升生活品質。Cochrane 系統性回顧指出，認知刺激有助於失智者的認知功能，並能改善溝通與社會互動。

**口腔方面**：多項病理解剖研究顯示，肺炎是失智症患者最主要的死因；研究也發現，在中重度失智的住院患者中，口腔衛生不良與吞嚥障礙和肺炎風險顯著相關。日本將咀嚼、吞嚥、說話等口腔機能的衰退稱為「口腔衰弱（Oral Frailty）」，並推廣口腔體操作為早期發現、早期介入的方法。

因此，本 App 聚焦兩個方向：**提升口腔機能**與**延緩認知退化**。

研究中的認知刺激，多半是由專人帶領的團體活動，健口動一動沒辦法取代這樣的課程。
希望讓健口動一動成為**互動的契機**，把家人的陪伴與互動融入遊戲和訓練（[Day3](https://ithelp.ithome.com.tw/articles/10412806)）。

---

## 核心功能

### 🦷 提升口腔機能：健口操

參考日本牙科醫師會「オーラルフレイル対策のための口腔体操」設計，口唇體操透過臉部網格偵測判定嘴型是否正確，發音體操用語音計次，其餘動作以計時方式引導完成。
開始前可以先做暖身（聳肩、抬頭、低頭、左右轉頭），由姿勢偵測確認動作。

| 動作 | 說明 | 判定方式 |
| --- | --- | --- |
| 口唇體操 | 嘴唇噘起發「屋～」↔ 嘴角拉開發「衣～」 | 臉部網格偵測（mouthPucker、mouthFunnel、mouthSmile、mouthStretch、jawOpen；左右成對的取平均） |
| 嘴唇與臉頰體操 | 鼓起雙頰 ↔ 收縮雙頰，反覆數次 | 計時引導 |
| 舌壓訓練 | 舌頂左右臉頰內側，手指從外抵抗，各 10 次 | 計時引導 |
| 發音體操 | 「怕／踏／卡／啦」每音 8 次，做 2 組 | 語音計次（Google Cloud STT；連不上或中途斷線時改按 +1） |
| 舌頭訓練 | 向下／向上／左右伸舌、沿嘴唇順時針與逆時針各繞一段 | 計時引導 |
| 唾液腺按摩 | 耳下腺、顎下腺、舌下腺依序按摩 | 計時引導 |

**引導方式**

- 根據實測回饋，每個動作都有自錄的語音口令（[Day29](https://ithelp.ithome.com.tw/articles/10424105)）。
- 臉頰、舌頭採用計時引導：Face Landmarker 的 cheekPuff 數值一直是 0，52 個表情係數裡也沒有 tongueOut（[Day11](https://ithelp.ithome.com.tw/articles/10417184)）。

**在地化調整**

- 發音體操 Pa・Ta・Ka・Ra 以「怕／踏／卡／啦」呈現，讓長者更容易看懂與操作（「啦」與日文 Ra 的發音部位不完全相同）。
- 考量台灣長者缺牙與活動假牙比例較高，以及安全因素，暫不納入口香糖咀嚼訓練。

### 🧠 延緩認知退化

| 功能 | 說明 | 狀態 | 文章 |
| --- | --- | --- | --- |
| 快問快答 | 雲端題庫（進快問快答時檢查、下載更新）加家人自己出的題（圖片或文字，可加錄音唸題），長輩限時作答 | ✅ Prototype | [Day6](https://ithelp.ithome.com.tw/articles/10414498) |
| 小精靈吃金幣 | 唸「怕／踏／卡／啦」操控小精靈上下左右移動 | ✅ Prototype | [Day6](https://ithelp.ithome.com.tw/articles/10414498)、[Day16～17](https://ithelp.ithome.com.tw/articles/10419395) |
| 俄羅斯方塊 | 唸「怕／踏／卡／啦」操控方塊左右移動、向下移動、旋轉 | ✅ Prototype | [Day6](https://ithelp.ithome.com.tw/articles/10414498)、[Day16～17](https://ithelp.ithome.com.tw/articles/10419395) |
| 尪仔標 | 2～6 人用同一台手機輪流，唸「怕／踏／卡／啦」移動自己的尪仔標，壓住別人就淘汰，壓住最多人的贏 | ✅ Prototype | — |
| 跟著音樂動一動 | 跟著兩首歌做動作（單人），由姿勢偵測判定 | ✅ Prototype | [Day24～26](https://ithelp.ithome.com.tw/articles/10422550) |

### 🤖 玩AI：和平安一起玩

「平安」是 App 裡由 Gemini 扮演的 AI 角色，用說話的方式陪全家一起玩，每場約 8 分鐘。

| 活動 | 說明 | 狀態 | 文章 |
| --- | --- | --- | --- |
| 一起說畫 | 大家用說的描述想畫的東西，平安把它畫出來，還可以再請平安修改 | ✅ Prototype | [Day22](https://ithelp.ithome.com.tw/articles/10421825) |
| 我們的好時光 | 看家人選的照片、聊往事，最後做成一張好時光卡片 | ✅ Prototype | [Day23](https://ithelp.ithome.com.tw/articles/10422192) |
| 家中尋寶 | 平安出謎語，大家在家裡找寶物、拿給鏡頭看 | ✅ Prototype | [Day23](https://ithelp.ithome.com.tw/articles/10422192) |

### 📅 紀錄

每次做完活動的時間、完成情形存在手機上，可以看這一週和過去的紀錄（月曆）。

---

## AI 技術應用

| 狀態 | 技術 | 執行位置 | 用途 | 文章 |
| --- | --- | --- | --- | --- |
| ✅ 使用中 | Google MediaPipe Face Landmarker | 手機 | 臉部網格偵測，判別健口操嘴型動作是否正確 | [Day7～11](https://ithelp.ithome.com.tw/articles/10415091) |
| ✅ 使用中 | Google Cloud Speech-to-Text（V2 Chirp 3） | 雲端（Cloud Run 串流） | 健口操發音體操的語音計次，以及小遊戲（吃金幣、俄羅斯方塊、尪仔標）的「怕／踏／卡／啦」語音指令 | [Day12](https://ithelp.ithome.com.tw/articles/10417548)、[Day16～17](https://ithelp.ithome.com.tw/articles/10419395) |
| ✅ 使用中 | Gemini API（Live API、Interactions API） | 雲端（Live 由 App 直連；領權杖、畫圖、看照片經 Cloud Functions for Firebase） | 玩AI：平安的即時語音對話、畫圖、看照片 | [Day18～23](https://ithelp.ithome.com.tw/articles/10420259) |
| ✅ 使用中 | Google MediaPipe Pose Landmarker | 手機 | 暖身、跟著音樂動一動的姿勢判定（單人） | [Day24～26](https://ithelp.ithome.com.tw/articles/10422550) |
| ✅ 已使用 | Lyria 3.5（Google AI Studio） | 開發時 | 暖身、跟著音樂動一動的背景音樂 | [Day19](https://ithelp.ithome.com.tw/articles/10420595)、[Day26](https://ithelp.ithome.com.tw/articles/10423130) |
| ✅ 已使用 | Google Stitch | 開發時 | 快問快答、吃金幣、俄羅斯方塊的畫面改版設計 | [Day27～28](https://ithelp.ithome.com.tw/articles/10423425) |

---

## 實作筆記

| 技術 | 做法 | 好處與實測 |
| --- | --- | --- |
| MediaPipe Face Landmarker | **影格留在原生端**：官方沒有 Face Landmarker 的 Flutter 套件，所以自己寫 iOS、Android 的原生橋接，影格在原生端分析，只把用得到的 87 個點（478 點取 87）和表情係數傳進 Dart | Galaxy A70 實測：用 camera 套件串流影格（720×480），每秒約 22 MB 傳進 Dart；自己橋接只傳結果，每秒約 40 KB 傳進 Dart（[Day10](https://ithelp.ithome.com.tw/articles/10416648)、[Day11](https://ithelp.ithome.com.tw/articles/10417184)） |
| Firebase App Check、Secret Manager | **只有自家 App 叫得動後端**：Cloud Functions 開啟 App Check 強制驗證；Cloud Run 語音服務沒有內建這項檢查，在升級成 WebSocket 之前自己驗證 App Check 權杖，並只放行自家 iOS、Android 的 App ID。Gemini 金鑰存在 Secret Manager，不進 App 和程式碼 | App 被拆開也找不到金鑰；知道服務網址，沒通過 App Check 也呼叫不了。Cloud Functions、Cloud Run 都實測過：curl 不帶或帶偽造的權杖，一律回 401；Cloud Functions 另外在 iPhone（App Attest）、Android 平板（Play Integrity）、Android 模擬器（debug provider）都測過（[Day15](https://ithelp.ithome.com.tw/articles/10418945)、[Day17](https://ithelp.ithome.com.tw/articles/10419892)） |
| Gemini Live API | **Gemini Live 的設定鎖在權杖裡**：App 先向 Cloud Functions 領一張暫時性權杖（只能開一場、1 分鐘內要連上）再連 Live；模型、系統指令等設定都鎖在權杖裡，App 改不了 | 權杖就算被拿走，也只能連一場、改不了設定。三項限制都測過：同一張權杖連第二次被拒、領到權杖過 1 分鐘才連被拒、連線時另外送一份系統指令沒有作用（[Day21](https://ithelp.ithome.com.tw/articles/10421443)） |
| Gemini Live API | **App 送一句提示，讓 Gemini 先開場**：Live 要先收到輸入才會回應，所以連上後 App 在背景送一句「[App] 活動開始」；系統指令寫明「[App]」開頭的訊息照著做、不要念出來 | 只在系統指令寫「先打招呼」：2 場等了 25 秒都沒開口；連上後先送這一句：30 場測試都由 Gemini 先開場，約 1.1～2.6 秒開口（[Day21](https://ithelp.ithome.com.tw/articles/10421443)） |
| Gemini Live API | **尋寶按一下才送一張**：家中尋寶是 Gemini 出謎語、家人把找到的寶物拿給鏡頭看。相機畫面一直顯示在手機上，但只有家人按下按鈕，才拍一張送進 Live | 一張 266 個影像 token、不到 US$0.0003。如果一直開著鏡頭送畫面（最多每秒一張），8 分鐘約 12.8 萬 token，光畫面就快占滿一場 Live 能容納的內容（上下文上限 128k token）（[Day23](https://ithelp.ithome.com.tw/articles/10422192)） |
| MediaPipe Pose Landmarker | **側彎同時看肩膀和頭，避免誤判**：跟著音樂動一動有「身體往左、往右彎」，也有「舉左手、舉右手」。判斷側彎時，除了兩肩一高一低，還要鼻子往同一側偏；距離都以肩寬為單位，坐遠坐近用同一個門檻 | 只看肩膀會誤判：舉手時，同一側的肩膀也會跟著抬高，看起來就像側彎。Galaxy A70 實測，舉左手就達到「往右彎」門檻的 1.45 倍。加看頭就分得開：真的側彎時，頭會跟著往旁邊偏（0.72～0.86 個肩寬）；只舉手時，頭幾乎不動（0.14 個肩寬以內）（[Day26](https://ithelp.ithome.com.tw/articles/10423130)） |
| MediaPipe Face、Pose Landmarker | **送進模型的影格不鏡像**：預覽畫面才鏡像（長輩看到像照鏡子），送進 Face、Pose 模型的影格維持原樣，模型回的左右就是本人的左右 | 模型回的左右不用再轉換。官方 Hand 範例會先鏡像再送進模型，結果左右整個對調：Galaxy A70 前鏡頭實測，舉左手 6／6 筆被判成 Right、舉右手 14／14 筆被判成 Left。回報後，官方在 Face Landmarker、Hand、Gesture 的文件補上說明（見下方「[回報給官方的 issue](#回報給官方的-issue)」，[Day11](https://ithelp.ithome.com.tw/articles/10417184)、[Day25](https://ithelp.ithome.com.tw/articles/10422854)） |

---

## 隱私與安全

不用註冊帳號（檢查快問快答雲端題庫時，App 會用 Firebase 匿名登入）。各種資料的去向：

| 資料 | 在哪裡處理 | 會不會保存 |
| --- | --- | --- |
| 健口操、暖身、跟著音樂動一動的鏡頭畫面 | 只在手機上分析，影格不上傳 | 不保存，只用偵測出的座標判定 |
| 發音體操、小遊戲說的話 | Cloud Run 語音服務 → Google Cloud STT | 語音服務不存錄音和辨識文字，log 只記秒數等用量 |
| 玩AI 活動中的聲音、暱稱 | Gemini Live API | 聲音不保存；長輩暱稱存在手機、下次自動帶入 |
| 好時光選的照片、設定寶物時拍的照片 | Cloud Functions → Gemini 看圖 | 請求設 `store: false`，Gemini 端不保存；寶物照片在手機留一份 |
| 家中尋寶按「給平安看」的那一張 | Gemini Live API | 不保存 |
| 畫的圖、好時光卡片、健口操獎狀 | 手機 | 自動存到手機相簿 |
| 活動紀錄、家人出的題目（圖片、錄音） | 手機 | 存在手機上，不上傳 |
| 快問快答雲端題庫 | 作者架設的 Cloudflare Worker | 只送匿名身分和 App Check 權杖，用來下載題目 |

- 玩AI 的三個活動開始前，會先說明哪些資料會傳給 Google Gemini，勾選同意才能開始；說明改了會再問一次。
- 自行架設時，處理家人的聲音、照片要用付費層的金鑰：免費層條款寫明不要送敏感或個人資訊（[Day15](https://ithelp.ithome.com.tw/articles/10418945)）。
- 家中尋寶：名稱含刀、剪、藥等字的寶物不收，並一律請家人陪著找（[Day23](https://ithelp.ithome.com.tw/articles/10422192)）。
- 開發端：Gemini 金鑰存在 Secret Manager；Cloud Functions 和語音服務都要先通過 App Check；Gemini Live 的設定鎖在只能用一次的暫時性權杖裡（[Day13～15](https://ithelp.ithome.com.tw/articles/10417949)、[Day17](https://ithelp.ithome.com.tw/articles/10419892)、[Day21](https://ithelp.ithome.com.tw/articles/10421443)）。

---

## 長輩友善設計

改版畫面前，先訂一張檢查表，再用 Google Stitch 設計，設計規則整理成 DESIGN.md（[Day27～28](https://ithelp.ithome.com.tw/articles/10423425)）：

| 項目 | 怎麼檢查 | 依據 |
| --- | --- | --- |
| 字夠大 | 系統字級開到最大，字跟著放大，不被切掉、不重疊 | WCAG 1.4.4：文字放大到 200% |
| 對比夠 | 文字和底色 4.5:1 以上；主要文字 7:1 以上 | WCAG 1.4.3（AA）、1.4.6（AAA） |
| 按鈕夠大、分得開 | 至少 44×44 pt、48×48 dp；按鈕之間留空隙 | Apple HIG、Android 開發者文件 |
| 一次一件事 | 一個畫面只有一個主要按鈕 | 照護原則：減少選擇（[Day3](https://ithelp.ithome.com.tw/articles/10412806)） |
| 圖示配文字 | 圖示旁邊都有字 | 圖示的意思，不一定人人看得懂 |
| 對錯不只靠顏色 | 答對、答錯除了顏色，也有文字或圖示 | WCAG 1.4.1 |

---

## 使用者實測

| 日期 | 地點 | 對象 |
| --- | --- | --- |
| 9/5 | 圓山花博（黑客松現場） | 2 位長輩 |
| 10/12 | 新莊社區大學 | 4 位，50～60 歲 |
| 10/13 | 台灣失智症協會 | 2 位副秘書長 |

- **新莊社大**：勾最多的是跟著音樂動一動（3 位）；七題「用起來怎麼樣」，沒有人勾哭臉，4 位都說下次還想玩。
- **台灣失智症協會**：玩AI 的三個活動，兩位都勾喜歡；建議先確定目標受眾，失智族群可以考慮活動分級，再加上引導、鼓勵。
- **實測後已調整（都在 0.5.0）**：家中尋寶加題庫、平安開場自我介紹、健口操加上自錄的口令、平安回話快一點、說話不被打斷。

詳見 [Day29](https://ithelp.ithome.com.tw/articles/10424105)。

---

## 回報給官方的 issue

| Issue | 文章 | 回報的內容 | 官方的回應 |
| --- | --- | --- | --- |
| [Cloud STT #567868709](https://issuetracker.google.com/issues/567868709) | Day16 | 「怕」念八次，只留下五個字 | Chirp 2、Chirp 3 刻意的保護機制，目前沒有參數可以調整 |
| [MediaPipe #6368](https://github.com/google-ai-edge/mediapipe/issues/6368) | Day11 | 表情係數的 *Left／*Right，以誰的左右為準 | 採納建議，在 Face Landmarker 指南和原始碼註解補上說明 |
| [MediaPipe #6376](https://github.com/google-ai-edge/mediapipe/issues/6376) | Day25 | Hand、Gesture 的左右手，以誰為準 | 採納建議，在 Hand、Gesture 指南和原始碼註解補上說明 |

---

## 開發紀錄：iThome 鐵人賽

**認識需求**

- Day 1：[長者照護 —— 口腔機能訓練與延緩認知退化](https://ithelp.ithome.com.tw/articles/10411253)
- Day 2：[什麼是失智症？](https://ithelp.ithome.com.tw/articles/10411829)
- Day 3：[失智症能治好嗎？](https://ithelp.ithome.com.tw/articles/10412806)
- Day 4：[口腔機能對長者重要嗎？](https://ithelp.ithome.com.tw/articles/10413139)
- Day 5：[為什麼日本推廣口腔體操？](https://ithelp.ithome.com.tw/articles/10413546)
- Day 6：[健口動一動 App：功能清單](https://ithelp.ithome.com.tw/articles/10414498)

**Google MediaPipe Face Landmarker**

- Day 7：[臉部偵測和臉部網格偵測不同嗎？ Face Detection vs. Face Mesh Detection](https://ithelp.ithome.com.tw/articles/10415091)
- Day 8：[少年，我看你面相不錯。你聽過 Google MediaPipe Face Landmarker 嗎？(上)](https://ithelp.ithome.com.tw/articles/10415600)
- Day 9：[少年，我看你面相不錯。你聽過 Google MediaPipe Face Landmarker 嗎？(中)](https://ithelp.ithome.com.tw/articles/10416196)
- Day 10：[少年，我看你面相不錯。你聽過 Google MediaPipe Face Landmarker 嗎？(下)](https://ithelp.ithome.com.tw/articles/10416648)
- Day 11：[Flutter : Google MediaPipe Face Landmarker](https://ithelp.ithome.com.tw/articles/10417184)

**Google Cloud Speech-to-Text、Cloud Functions for Firebase**

- Day 12：[雲端語音辨識：Google Cloud Speech to Text](https://ithelp.ithome.com.tw/articles/10417548)
- Day 13：[Cloud Functions for Firebase（上）](https://ithelp.ithome.com.tw/articles/10417949)
- Day 14：[Cloud Functions for Firebase（中）](https://ithelp.ithome.com.tw/articles/10418440)
- Day 15：[Cloud Functions for Firebase（下）](https://ithelp.ithome.com.tw/articles/10418945)
- Day 16：[Flutter : Google Cloud Speech to Text（上）](https://ithelp.ithome.com.tw/articles/10419395)
- Day 17：[Flutter : Google Cloud Speech to Text（下）](https://ithelp.ithome.com.tw/articles/10419892)

**Google AI Studio、Gemini API**

- Day 18：[Google AI Studio：師爺 Gemini 登場（上）](https://ithelp.ithome.com.tw/articles/10420259)
- Day 19：[Google AI Studio：師爺 Gemini 登場（中）](https://ithelp.ithome.com.tw/articles/10420595)
- Day 20：[Google AI Studio：師爺 Gemini 登場（下）](https://ithelp.ithome.com.tw/articles/10420950)
- Day 21：[Gemini API：師爺正式聘用（上）](https://ithelp.ithome.com.tw/articles/10421443)
- Day 22：[Gemini API：師爺正式聘用（中）](https://ithelp.ithome.com.tw/articles/10421825)
- Day 23：[Gemini API：師爺正式聘用（下）](https://ithelp.ithome.com.tw/articles/10422192)

**Google MediaPipe Pose、Hand、Gesture、Holistic**

- Day 24：[少年，我看你骨骼精奇。Google MediaPipe Pose、Hand、Gesture、Holistic 你聽過嗎？（上）](https://ithelp.ithome.com.tw/articles/10422550)
- Day 25：[少年，我看你骨骼精奇。Google MediaPipe Pose、Hand、Gesture、Holistic 你聽過嗎？（中）](https://ithelp.ithome.com.tw/articles/10422854)
- Day 26：[少年，我看你骨骼精奇。Google MediaPipe Pose、Hand、Gesture、Holistic 你聽過嗎？（下）](https://ithelp.ithome.com.tw/articles/10423130)

**Google Stitch**

- Day 27：[Google Stitch：妙筆俠客登場（上）](https://ithelp.ithome.com.tw/articles/10423425)
- Day 28：[Google Stitch：妙筆俠客登場（下）](https://ithelp.ithome.com.tw/articles/10423760)

**實測與回顧**

- Day 29：[使用者實測與改善方向](https://ithelp.ithome.com.tw/articles/10424105)
- Day 30：[洋流慧聚，淨土在前。](https://ithelp.ithome.com.tw/articles/10424365)

---

## 主要參考資料

- 日本牙科醫師會〈オーラルフレイル対策のための口腔体操〉
- 日本厚生勞動省〈介護予防マニュアル 第4版〉
- 衛生福利部（2025）。《長期照顧十年計畫3.0（115~124年）（核定本）》
- 衛生福利部《失智症診療手冊》（106年，第三版）
- World Health Organization. (2026). *Risk reduction of cognitive decline and dementia: WHO guidelines* (2nd ed.)
- Woods B, et al. (2023). *Cognitive stimulation to improve cognitive functioning in people with dementia.* Cochrane Database of Systematic Reviews.
- Funayama M, et al. (2023). *Pneumonia Risk Increased by Dementia-Related Daily Living Difficulties: Poor Oral Hygiene and Dysphagia as Contributing Factors.* The American Journal of Geriatric Psychiatry, 31(11), 877–885.
- Tanaka T, Hirano H, Ikebe K, et al. (2024). *Consensus statement on "Oral frailty" from the Japan Geriatrics Society, the Japanese Society of Gerodontology, and the Japanese Association on Sarcopenia and Frailty.* Geriatrics & Gerontology International, 24(11), 1111–1119.

完整參考資料請見各篇鐵人賽文章。

---

## 免責聲明

本 App 為日常保健訓練的輔助工具，**非醫療器材，不提供診斷或治療建議**。

口腔體操請依個人身體狀況進行。如已有明顯吞嚥或口腔功能問題，請先尋求牙科或相關醫療專業評估。

健口操內容為參考日本牙科醫師會公開教材的繁體中文整理，非官方版本。

---

## 第三方服務、資料與素材

| 項目 | 來源 | 授權 |
| --- | --- | --- |
| MediaPipe Tasks Vision（iOS Pod、Android `com.google.mediapipe:tasks-vision`） | google-ai-edge/mediapipe | Apache-2.0 |
| `face_landmarker.task` 模型 | MediaPipe Face Landmarker model card | Apache-2.0 |
| `pose_landmarker_lite.task`、`pose_landmarker_full.task` 模型 | MediaPipe Pose Landmarker | Apache-2.0 |
| OpenCC 簡繁對照資料（用來產生 `lib/core/text/traditional_chinese_data.dart`） | BYVoid/OpenCC | Apache-2.0 |
| 教育部《常用國字標準字體表》《次常用國字標準字體表》（同上） | ButTaiwan/cjktables 整理的純文字版 | repo 未標示授權 |
| CameraX（Android `androidx.camera` 1.4.2） | Jetpack CameraX | Apache-2.0 |
| `record` 6.2.1 | pub.dev | BSD-3-Clause |
| `audioplayers` 6.7.1 | pub.dev | MIT |
| `image_picker` 1.2.2 | pub.dev | BSD-3-Clause |
| `path_provider` 2.1.5 / `share_plus` 12.0.2 | pub.dev | BSD-3-Clause |
| `firebase_core` 4.15.2 / `firebase_app_check` 0.4.9 / `firebase_auth` 6.7.1 / `cloud_functions` 6.5.1 | pub.dev | BSD-3-Clause |
| `camera` 0.12.0+1 / `gal` 2.3.3 / `url_launcher` 6.3.3 | pub.dev | BSD-3-Clause |
| `drift` 2.31.0 / `drift_flutter` 0.2.8 / `sqlite3` 2.9.4 / `sqlite3_flutter_libs` 0.5.42 | pub.dev | MIT |
| Flutter SDK | flutter/flutter | BSD-3-Clause |
| 快問快答題庫的圖片 | AI 生成，專案自有 | 可自由使用 |
| 暖身、跟著音樂動一動的背景音樂 | AI 生成，專案自有 | 可自由使用 |

只列 App 使用的套件、模型與素材；開發工具與 Node.js 套件見 `pubspec.yaml` 與各 `package.json`。

---

## 自行架設

本專案部署的 Gemini 與語音服務之後會關閉，repo 也不含金鑰與專案設定檔（`.firebaserc`、`google-services.json`、`GoogleService-Info.plist`、`lib/firebase_options.dart`、`dart_defines.json` 都列在 `.gitignore`）。
所以要編譯執行，需要準備自己的 Firebase 專案；要用玩AI 和語音功能，還需要自己的 Gemini API 金鑰和 Google Cloud 專案。快問快答的題庫固定從作者架設的雲端題庫（Cloudflare Worker）下載，不用另外設定。

**前置需求**

- Flutter 3.50（Dart 3.14）、Node.js 24、Firebase CLI、Google Cloud CLI（gcloud）
- iOS 依賴使用 CocoaPods 安裝：`pubspec.yaml` 關閉了 Swift Package Manager（`enable-swift-package-manager: false`），因為專案路徑含中文，Flutter 3.50 的 SPM 解析套件路徑會失敗
- Firebase 專案要用 Blaze 方案（Cloud Functions、Cloud Run 需要）
- Gemini API 與 Cloud Speech-to-Text 依用量計費，且沒有每位使用者的用量上限，建議設定[預算警示](https://cloud.google.com/billing/docs/how-to/budgets)

| 步驟 | 必要性 | 對應功能 | 沒設定時 |
| --- | --- | --- | --- |
| a. Firebase 專案 | 必要 | 整個 App | 無法編譯 |
| b. Gemini（Cloud Functions） | 選用 | 玩AI 分頁 | 玩AI 的活動無法連線 |
| c. 語音（Cloud Run） | 選用 | 發音體操；吃金幣、俄羅斯方塊、尪仔標的語音操作 | 不開麥克風；遊戲改用手指操作，發音體操改按 +1 |

### a. Firebase 專案

1. 在 [Firebase 主控台](https://console.firebase.google.com/)建立專案，升級為 Blaze 方案。
2. 產生設定檔（iOS、Android 都要註冊）並指定專案：

   ```bash
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<專案 ID>
   firebase use --add          # repo 沒附 .firebaserc
   ```

   套件名稱／Bundle ID 是 `tw.aarontsai.kenkou`；在實體 iPhone 上執行要用自己的 Apple 開發者帳號簽章，必要時換掉 Bundle ID，再跑一次 `flutterfire configure`。
3. 啟用 App Check：iOS 註冊 App Attest、Android 註冊 Play Integrity（release 版用）。
4. debug 版用偵錯權杖：在 App Check 的「管理偵錯權杖」新增一組，填進 `dart_defines.json` 的 `APP_CHECK_DEBUG_TOKEN`（見 d）。
   沒填時，Firebase SDK 會自動產生一組並印在原生 log（iOS：Xcode Console；Android：logcat），把它加進清單即可。沒登錄的權杖會被 Cloud Functions 與語音服務拒絕。

### b. Gemini：Cloud Functions

API 金鑰存在 Functions Secret `GEMINI_API_KEY`，不在 App 與程式碼裡。

1. 在 [Google AI Studio](https://aistudio.google.com/apikey) 申請 Gemini API 金鑰。
2. 設定 Secret 並部署（部署前會跑 lint；`kenkou-app` 是 `firebase.json` 裡的 codebase 名稱）：

   ```bash
   npm --prefix functions install
   firebase functions:secrets:set GEMINI_API_KEY
   firebase deploy --only functions:kenkou-app
   ```

- 區域是 `asia-east1`，`functions/index.js` 和 App 的 `lib/core/live/live_session.dart`、`lib/features/live_chat/data/draw_service.dart`、`lib/features/live_chat/data/photo_service.dart` 要一致。
- 函式強制驗證 App Check，要先完成 a 的步驟 3、4。

### c. 語音：STT 串流服務

1. 照 [`cloud/stt-stream/README.md`](cloud/stt-stream/README.md) 部署到 Cloud Run；服務的 `ALLOWED_APP_IDS` 要列入 iOS 與 Android 兩個 Firebase App ID。
2. 把部署後的服務網址（`https://…run.app`）開頭換成 `wss://`、結尾加 `/stt`，填進 `dart_defines.json` 的 `STT_STREAM_URL`。

連線中斷時，同樣改用手指操作或按 +1。

### d. 執行

```bash
cp dart_defines.example.json dart_defines.json   # 換成自己的設定；留空字串等於沒設定
flutter pub get
flutter devices                                  # 查裝置 ID
flutter run --dart-define-from-file=dart_defines.json -d <裝置 ID>
```

`dart_defines.json` 有兩個值：`APP_CHECK_DEBUG_TOKEN`（a 的步驟 4）、`STT_STREAM_URL`（c）。沒加 `--dart-define-from-file` 時，這些設定都不會生效。

---

## License

本專案採用 **MIT License**，詳見根目錄的 [`LICENSE`](LICENSE)。
