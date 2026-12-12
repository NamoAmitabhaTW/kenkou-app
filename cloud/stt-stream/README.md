# STT 串流服務（cloud/stt-stream）

小遊戲（吃金幣、俄羅斯方塊、尪仔標）用語音念「怕／踏／卡／啦」來操控，辨識靠的就是這個服務。
它是一個跑在 Google Cloud Run 的小程式（Node.js 24），App 不放任何金鑰，金鑰的工作交給服務自己的服務帳戶。

```text
App 麥克風 PCM ─WebSocket（App Check 權杖）→ Cloud Run（這個服務）─gRPC→ Cloud Speech-to-Text
              ←────────── 暫時／定稿文字 ──────────┘
```

服務在開 STT 串流之前，會先驗兩件事：

1. 連線標頭 `X-Firebase-AppCheck` 的 App Check 權杖是真的。
2. 權杖所屬的 App ID 在白名單 `ALLOWED_APP_IDS` 裡。

兩件事都過了才會連 Cloud STT（要花錢的那一步）。

## 連線協定（簡述）

完整寫法看 App 端的 `lib/core/voice/cloud_speech_stream.dart`。

1. 連 `wss://<服務網址>/stt`，標頭帶 `X-Firebase-AppCheck: <App Check 權杖>`。
2. 連上後送 JSON：`{"type":"start","exerciseId":"patakala","adaptation":true,"provider":"chirp_3"}`。
3. 收到 `{"type":"ready", ...}` 才開始送錄音：16 kHz、單聲道、16-bit PCM，每段一個 binary 訊息，最多 6400 bytes。
4. 邊錄邊收到 `{"type":"result","transcript":"...","isFinal":false|true}`。
5. 錄完送 `{"type":"stop"}`，服務把最後的定稿送完後回 `{"type":"done", ...}` 並關閉連線。
6. 出錯會收到 `{"type":"error", ...}`。

服務自己的上限（`server.js` 的 `DEFAULT_LIMITS`）：同一個執行個體最多 2 條連線、每分鐘最多開 12 條串流、
一條串流最多 180 秒錄音（整條連線最多 220 秒）。

## 檔案

| 檔案 | 用途 |
| --- | --- |
| `index.js` | 入口，讀 `PORT`（Cloud Run 會給）並啟動服務 |
| `runtime.js` | 讀環境變數、建立 App Check 驗證與 Cloud STT 連線；不在 Cloud Run 上跑會直接拒絕啟動 |
| `server.js` | WebSocket 閘道：驗證、協定、時間與大小上限 |
| `config.js` | 練習 ID、語音調適提示詞、送給 Cloud STT 的辨識設定（V2 Chirp 3、V1 標準模型） |
| `Dockerfile`、`package.json`、`package-lock.json` | 建置映像檔用 |
| `test/gateway.test.js` | 不連雲端的單元測試 |

## 本機跑測試（不用雲端、不花錢）

```bash
cd cloud/stt-stream
npm ci
npm test
```

- 需要 Node.js 24（`package.json` 的 `engines`）。`npm ci` 會在這個資料夾產生 `node_modules/`，已被 `.gitignore` 擋掉。
- 測試全部用假的 App Check 和假的語音串流，不會連 Google。
- 其中一條測試（`deployment catalog and fixed hints match the existing recognizer`）要比對
  `functions/speech/exercises.js`。這個檔案不在這個 repo 裡，所以那一條會自動略過（顯示 skipped），不是錯誤。
- 服務本身不能直接在自己的電腦上啟動：`runtime.js` 要求有 `K_SERVICE`（Cloud Run 才有），而且不接受金鑰檔。

## 部署到你自己的 Google Cloud 專案

下面用 `gcloud` 指令，設定值是照作者自己的部署設定換算來的（對照表在後面）。
需要先有：

- 一個開了帳單（Blaze）的 Firebase／Google Cloud 專案，也就是 App 用的同一個專案（App Check 權杖要同一個專案才驗得過）。
- 安裝 [Google Cloud CLI](https://cloud.google.com/sdk/docs/install)，而且部署的人在專案裡有足夠的權限（專案擁有者最省事）。
- 提醒：Cloud Run 與 Cloud Speech-to-Text 都按用量收費。服務設成沒人用時 0 個執行個體，STT 是依送進去的錄音秒數計費。

### 1. 設定變數

```bash
export PROJECT_ID="你的專案ID"
export REGION="asia-east1"
export SERVICE="stt-stream"        # 服務名稱，可以自訂
export RUNTIME_SA="$SERVICE@$PROJECT_ID.iam.gserviceaccount.com"

gcloud auth login
gcloud config set project "$PROJECT_ID"
```

### 2. 開需要的 API

```bash
gcloud services enable \
  run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
  storage.googleapis.com iam.googleapis.com speech.googleapis.com \
  firebaseappcheck.googleapis.com
```

### 3. 建立服務帳戶，只給 Speech-to-Text 的權限

服務在 Cloud Run 上用這個帳戶呼叫 Cloud STT，執行時只需要 `roles/speech.client`。

```bash
gcloud iam service-accounts create "$SERVICE" --display-name="$SERVICE"

gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:$RUNTIME_SA" \
  --role="roles/speech.client"
```

如果指令問你要不要加條件（condition），選 `None`。

### 4. 找出 App ID

白名單要列的是 Firebase 的 **App ID**（長得像 `1:123456789012:ios:abcdef...`），不是 Bundle ID。
**iOS 和 Android 都要有，各一個。** 查法：

- Firebase 主控台 → 專案設定 → 一般 → 你的應用程式 → 應用程式 ID；或
- 看 `flutterfire configure` 產生的檔案：`android/app/google-services.json` 的 `mobilesdk_app_id`、
  `ios/Runner/GoogleService-Info.plist` 的 `GOOGLE_APP_ID`。

```bash
export IOS_APP_ID="1:...:ios:..."
export ANDROID_APP_ID="1:...:android:..."
```

### 5. 部署

在這個資料夾（`cloud/stt-stream/`）執行。第一次會問要不要建立 Artifact Registry 儲存庫（`cloud-run-source-deploy`），回 `Y`。

```bash
gcloud run deploy "$SERVICE" \
  --source . \
  --region "$REGION" \
  --service-account "$RUNTIME_SA" \
  --no-invoker-iam-check \
  --ingress all \
  --timeout 240s \
  --concurrency 4 \
  --min-instances 0 \
  --max-instances 1 \
  --cpu 1 \
  --memory 256Mi \
  --cpu-throttling \
  --no-cpu-boost \
  --labels app=kenkou,component=stt-stream \
  --set-env-vars "^;^GOOGLE_CLOUD_PROJECT=$PROJECT_ID;ALLOWED_APP_IDS=$IOS_APP_ID,$ANDROID_APP_ID"
```

幾個地方白話說明：

- `--no-invoker-iam-check`：關掉 Cloud Run 自己的「誰能呼叫」檢查，因為手機沒有 Google 帳號可以簽章。
  驗證改由服務自己做（App Check 加白名單）。
  如果你的 gcloud 版本沒有這個旗標（先 `gcloud components update`），或組織政策不允許，
  可以改用 `--allow-unauthenticated`，效果相同：任何人都能連到服務，但沒有有效的 App Check 權杖都會被拒絕。
- `--set-env-vars` 裡的 `^;^`：環境變數的值（`ALLOWED_APP_IDS`）裡有逗號，會跟 gcloud 預設的分隔符號衝突，
  所以用 gcloud 的跳脫語法 `^分隔符號^` 把變數之間的分隔符號換成分號。
  說明見 [`gcloud topic escaping`](https://cloud.google.com/sdk/gcloud/reference/topic/escaping)
  （官方範例：`--dict-flag=^:^a=b,c:d=f,g` 會得到 `{'a': 'b,c', 'd': 'f,g'}`）。
  整串要用引號包起來，不然 `;` 會被 shell 當成指令結束。
- `--max-instances 1`：作者為了控制費用設成 1，同時使用的人多了可以調大。
  `GOOGLE_CLOUD_PROJECT`：Cloud Run 不會自動給，服務一定要有。

### 6. 拿到服務網址，填進 App

```bash
gcloud run services describe "$SERVICE" --region "$REGION" --format 'value(status.url)'
```

會印出 `https://...a.run.app`。App 要的是把 `https://` 換成 `wss://`、後面加 `/stt`：

```text
wss://你的服務.a.run.app/stt
```

填進 `dart_defines.json` 的 `STT_STREAM_URL`（做法見根目錄 `README.md` 的「自己架設」）。

想確認服務有起來，可以用瀏覽器或 `curl -i https://你的服務.a.run.app/` 開根目錄，回 404 就代表容器正常在跑。
不要測 `/healthz`：Cloud Run 保留了結尾是 z 的部分路徑，`/healthz` 在到達容器之前就會被 Cloud Run 回 404。

## 白名單的眉角（很容易踩到）

`ALLOWED_APP_IDS` 是**一個**環境變數，值是用逗號分隔的 App ID 清單。

- iOS、Android 的 App ID 都要列。少列一個，那個平台的 App 連線就會被拒絕（HTTP 403），遊戲會改成手指操作。
- 之後想改白名單，不管用 `--set-env-vars`、`--update-env-vars` 還是 `--env-vars-file`，
  `ALLOWED_APP_IDS` 都是**整個值被取代**，不是附加。一定要把所有 App ID 重新列完整。
- `--set-env-vars` 和 `--env-vars-file` 還更徹底：官方說明寫「所有既有的環境變數會先被移除」，
  所以 `GOOGLE_CLOUD_PROJECT` 也要一起帶，漏了服務就起不來。
  只想改一個變數、不動其他的，用 `--update-env-vars`。
- 作者自己就踩過：重新部署時用了固定的 App ID 清單，把後來加進去的 App ID 蓋掉，結果那個 App 就連不上。
- 只更新程式、不動環境變數時，重新執行 `gcloud run deploy "$SERVICE" --source . --region "$REGION"`，
  不要帶 `--set-env-vars`，Cloud Run 會沿用上一版的環境變數（沿用行為待確認，部署後請再看一次清單）。
- 看目前線上的白名單：

  ```bash
  gcloud run services describe "$SERVICE" --region "$REGION" --format export | grep -A1 ALLOWED_APP_IDS
  ```

不想處理跳脫符號，可以改用檔案（官方說明：`--env-vars-file` 吃 YAML，一樣是整組取代）。
`env.yaml` 不要提交進 git：

```yaml
GOOGLE_CLOUD_PROJECT: "你的專案ID"
ALLOWED_APP_IDS: "1:...:ios:...,1:...:android:..."
```

```bash
gcloud run deploy "$SERVICE" --source . --region "$REGION" --env-vars-file env.yaml
# 其他旗標同上一節
```

### 連線被拒絕時看狀態碼

| 狀態碼 | 常見原因 |
| --- | --- |
| 401 | 沒帶 App Check 權杖，或權杖驗證失敗（debug 版沒有把 debug token 加進 Firebase 主控台的 App Check） |
| 403 | 權杖是真的，但 App ID 不在 `ALLOWED_APP_IDS` |
| 404 | 路徑不是 `/stt` |
| 429 | 同時連線太多（上限 2 條） |

## 作者部署設定對照表

來源是作者的部署腳本（`deploy.cjs`，直接打 Cloud Run、Cloud Build、IAM 的 API，這個 repo 沒有附，
因為它寫死了作者的專案資訊）。下表是它設定的值，以及上面指令用到的對應旗標。

| 項目 | 作者的設定 | gcloud 對應 |
| --- | --- | --- |
| 區域 | `asia-east1` | `--region` |
| 服務名稱 | 自訂（上面範例用 `stt-stream`） | `gcloud run deploy` 的第一個參數 |
| 執行用服務帳戶 | `<服務名稱>@<專案>.iam.gserviceaccount.com` | `--service-account` |
| 服務帳戶角色 | `roles/speech.client` | `gcloud projects add-iam-policy-binding` |
| 要開的 API | run、cloudbuild、artifactregistry、storage、iam、speech、firebaseappcheck | `gcloud services enable` |
| 請求逾時 | 240 秒 | `--timeout 240s` |
| 單一執行個體並行請求數 | 4 | `--concurrency 4` |
| 執行個體數 | 最少 0、最多 1 | `--min-instances 0`、`--max-instances 1` |
| CPU、記憶體 | 1 CPU、256 MiB | `--cpu 1`、`--memory 256Mi` |
| CPU 節流 | 開（沒有請求時降速） | `--cpu-throttling` |
| 啟動加速 | 關 | `--no-cpu-boost` |
| 入口（ingress） | 全部（`INGRESS_TRAFFIC_ALL`） | `--ingress all` |
| Cloud Run 呼叫者檢查 | 關（`invokerIamDisabled: true`） | `--no-invoker-iam-check` |
| 標籤 | `app=kenkou`、`component=stt-stream` | `--labels` |
| 容器埠 | 8080 | 預設值，不用設 |
| 環境變數 | `GOOGLE_CLOUD_PROJECT`、`ALLOWED_APP_IDS` | `--set-env-vars` |

作者的腳本另外用自己的儲存空間和 Artifact Registry 儲存庫、專用的建置服務帳戶，把原始碼打包後交給 Cloud Build 建置。
上面的 `gcloud run deploy --source .` 把這些步驟交給 gcloud 自動處理，效果相同，但沒有專用的建置服務帳戶。

## 還沒驗證的地方

- 上面的 `gcloud` 指令沒有在全新的專案從頭完整跑過，是照作者的設定和 gcloud 官方文件整理的。
  旗標名稱和跳脫語法已對照官方說明；`--no-invoker-iam-check` 在官方說明裡沒有標示是否正式版（GA），較舊的 gcloud 可能沒有。
- `gcloud run deploy --source` 第一次建置需要的角色（Cloud Build、Artifact Registry）在新專案可能要另外補，
  請照 gcloud 印出的錯誤訊息處理。
- 重新部署時沿用環境變數的行為，請部署後用上面的指令確認一次。
