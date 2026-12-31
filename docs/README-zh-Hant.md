[English](../README.md) | [简体中文](README-zh.md) | [繁體中文](README-zh-Hant.md) | [Русский](README-ru.md)

# ParseCrate

**開源、自託管的文件處理 API。**

[![建置狀態](https://github.com/hwdsl2/parsecrate/actions/workflows/main.yml/badge.svg)](https://github.com/hwdsl2/parsecrate/actions/workflows/main.yml) &nbsp;[![Docker Pulls](https://raw.githubusercontent.com/hwdsl2/badges/main/img/docker-pulls-docling-server.svg)](https://hub.docker.com/r/hwdsl2/docling-server) &nbsp;[![License: MIT](images/license.svg)](https://opensource.org/licenses/MIT) &nbsp;[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://selfhostedaistack.com/parsecrate-notebook)

ParseCrate 是一個自託管的文件處理 API，由 [Docling](https://github.com/docling-project/docling) 和 [docling-serve](https://github.com/docling-project/docling-serve) 提供支援。可在自己的伺服器上將 PDF、DOCX、PPTX、XLSX、HTML、Markdown、LaTeX 及其他支援的格式轉換為結構化的 Markdown、JSON 或 HTML。可使用 Docker 在 CPU 或 NVIDIA GPU 上部署。

> 本專案原名為 `docker-docling`，由 [hwdsl2](https://github.com/hwdsl2) 維護。Docker 映像名稱仍為 `hwdsl2/docling-server`。

**功能特性：**

- **文件轉換 API：** 將 PDF、DOCX、PPTX、HTML 等轉換為 Markdown/JSON
- **私密的本地處理：** 文件資料留在您的伺服器上，不傳送給第三方
- **版面、OCR 與表格辨識：** 由 [IBM Docling](https://github.com/docling-project/docling) 驅動 — 高精度的版面分析、OCR 和表格結構辨識
- **彈性的輸入與處理方式：** 支援同步和非同步轉換，檔案上傳和基於 URL 的輸入
- **RAG 分塊：** 為 RAG 應用程式提供分塊端點（階層式分塊和混合分塊）
- **Web 體驗介面：** 可選的 Web UI 示範介面 (`DOCLING_ENABLE_UI`)
- **CPU 與 GPU 支援：** 可在 CPU 上執行，或使用 `:cuda` 映像啟用 NVIDIA GPU 加速。
- **離線執行：** 使用預先快取的模型無需網際網路連線 (`DOCLING_LOCAL_ONLY`)
- **自動建置：** 透過 [GitHub Actions](https://github.com/hwdsl2/parsecrate/actions) 自動建置並發布

**線上試用：** [在 Colab 中開啟](https://selfhostedaistack.com/parsecrate-notebook)（無需 Docker 或本機安裝）

**另提供：** [EmbedCrate](https://github.com/hwdsl2/embedcrate/blob/main/docs/README-zh-Hant.md)（文字向量化）、[InferCrate](https://github.com/hwdsl2/infercrate/blob/main/docs/README-zh-Hant.md)（在本機執行語言模型）和 [Self-Hosted AI Stack](https://github.com/hwdsl2/self-hosted-ai-stack/blob/main/docs/README-zh-Hant.md)（文件問答）。

> 📘 **The Self-Hosted AI Builder’s Guide** 說明如何設定此服務，並將其與其他自架 AI 工具整合。 **電子書現價 $0.99**（[Kindle](https://books2read.com/aiguide?store=amazon)、[Google Play](https://books2read.com/aiguide?store=google)） · [平裝書](https://books2read.com/aiguide?store=amazon-paperback&format=PAPERBACK)

## 快速開始

使用以下指令啟動 ParseCrate 伺服器：

```bash
docker run \
    --name docling \
    --restart=always \
    -v docling-data:/var/lib/docling \
    -p 5001:5001 \
    -d hwdsl2/docling-server
```

> [!NOTE]
> 如需面向網際網路的部署，請使用[反向代理](#使用反向代理)來新增 HTTPS。同時，請將上述 `docker run` 命令中的 `-p 5001:5001` 替換為 `-p 127.0.0.1:5001:5001`，以防止從外部直接存取未加密連接埠。

<details>
<summary><strong>使用 docker-compose 搭配 GPU（NVIDIA CUDA）</strong></summary>

為 GPU 部署提供了獨立的 `docker-compose.cuda.yml`：

```bash
cp docling.env.example docling.env
# 按需編輯 docling.env，然後：
docker compose -f docker-compose.cuda.yml up -d
docker logs docling
```

`docker-compose.cuda.yml` 範例（已包含在儲存庫中）：

```yaml
services:
  docling:
    image: hwdsl2/docling-server:cuda
    container_name: docling
    restart: always
    ports:
      - "5001:5001/tcp"  # 使用主機反向代理時，改為 "127.0.0.1:5001:5001/tcp"
    volumes:
      - docling-data:/var/lib/docling
      - ./docling.env:/docling.env:ro
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: 1
              capabilities: [gpu]

volumes:
  docling-data:
    name: docling-data
```

在 env 檔案中設定 `DOCLING_DEVICE=cuda`（或 `auto`）以使用 GPU。

</details>

<details>
<summary><strong>GPU 快速開始（NVIDIA CUDA）</strong></summary>

如果您有 NVIDIA GPU，可使用 `:cuda` 映像進行硬體加速推論：

```bash
docker run \
    --name docling \
    --restart=always \
    --gpus=all \
    -v docling-data:/var/lib/docling \
    -p 5001:5001 \
    -d hwdsl2/docling-server:cuda
```

**需求：** NVIDIA GPU、[NVIDIA 驅動程式](https://www.nvidia.com/en-us/drivers/) 575.57.08+（Linux）或 576.57+（Windows），以及主機上已安裝 [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html)。`:cuda` 映像僅支援 `linux/amd64`。

</details>

模型已內建在映像中，首次啟動時載入記憶體。查看日誌確認伺服器已就緒：

```bash
docker logs docling
```

看到 "ParseCrate document parsing server is ready" 後，轉換您的第一個文件：

新的持久化安裝需要 API 金鑰。取得金鑰以用於以下範例：

```bash
parse_api_key="$(docker exec docling docling_manage --getkey)"
```

```bash
curl -X POST http://您的伺服器IP:5001/v1/convert/source \
    -H "X-Api-Key: $parse_api_key" \
    -H "Content-Type: application/json" \
    -d '{"sources": [{"kind": "http", "url": "https://arxiv.org/pdf/2501.17887"}]}'
```

## 社群

- 📬 [取得專案更新與免費部署指南](https://selfhostedstack.beehiiv.com/subscribe?utm_campaign=ai-zh-hant)（每月 1–2 封電子郵件；指南為英文 PDF）
- 💬 加入 [r/selfhostedstack](https://www.reddit.com/r/selfhostedstack/) 社群，參與討論與專案展示
- ⭐ 如果你覺得本專案有用，請為儲存庫加星——這能幫助更多人發現它。

<details>
<summary>自託管 VPN 與網路專案</summary>

- [Setup IPsec VPN](https://github.com/hwdsl2/setup-ipsec-vpn/blob/master/README-zh-Hant.md)
- [Docker 上的 IPsec VPN](https://github.com/hwdsl2/docker-ipsec-vpn-server/blob/master/README-zh-Hant.md)
- [WireGuard](https://github.com/hwdsl2/docker-wireguard/blob/main/docs/README-zh-Hant.md)
- [OpenVPN](https://github.com/hwdsl2/docker-openvpn/blob/main/docs/README-zh-Hant.md)
- [Headscale](https://github.com/hwdsl2/docker-headscale/blob/main/docs/README-zh-Hant.md)

</details>

## 系統需求

- 已安裝 Docker 的 Linux 伺服器（本機或雲端）
- 支援的架構：`amd64`（x86_64）、`arm64`（aarch64）
- 最低記憶體：約 2 GB 可用（使用預設模型進行 CPU 推論）
- 文件轉換**不需要**網際網路連線（模型已內建在映像中）。僅在從 URL 取得文件時需要網路。

**GPU 加速（`:cuda` 映像）需求：**

- 支援 CUDA 的 NVIDIA GPU（計算能力 6.0+）
- 主機已安裝 [NVIDIA 驅動程式](https://www.nvidia.com/en-us/drivers/) 575.57.08+（Linux）或 576.57+（Windows）
- 已安裝 [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html)
- `:cuda` 映像僅支援 `linux/amd64`

如需面向公網部署，請參閱[使用反向代理](#使用反向代理)以啟用 HTTPS。

## 下載

從 [Docker Hub](https://hub.docker.com/r/hwdsl2/docling-server/) 取得可信建置：

```bash
docker pull hwdsl2/docling-server
```

也可從 [Quay.io](https://quay.io/repository/hwdsl2/docling-server) 下載：

```bash
docker pull quay.io/hwdsl2/docling-server
docker image tag quay.io/hwdsl2/docling-server hwdsl2/docling-server
```
如需 NVIDIA GPU 加速，請拉取 `:cuda` 標籤：

```bash
docker pull hwdsl2/docling-server:cuda
```

支援平台：`linux/amd64` 和 `linux/arm64`。`:cuda` 標籤僅支援 `linux/amd64`。

## 環境變數

所有變數均為可選。掛載 `/var/lib/docling` 資料卷的新安裝會自動產生 API 金鑰。沒有金鑰的既有安裝會保持開放以相容舊行為。

此 Docker 映像使用以下變數，可在 `env` 檔案中宣告（參見[範例](../docling.env.example)）：

| 變數 | 說明 | 預設值 |
|---|---|---|
| `DOCLING_PORT` | API 的 HTTP 連接埠（1–65535）。 | `5001` |
| `DOCLING_API_KEY` | 可選的 API 金鑰。新持久化安裝會自動產生。設定後，轉換/分塊 API 請求須包含 `X-Api-Key: <key>` 標頭。健康檢查和版本端點不需要金鑰。明確設定為空可停用驗證。 | 新持久化安裝自動產生 |
| `DOCLING_LOG_LEVEL` | 日誌等級：`DEBUG`、`INFO`、`WARNING`、`ERROR`。 | `INFO` |
| `DOCLING_WORKERS` | Uvicorn 工作程序數。在多核心系統上增加可提高吞吐量。每個工作程序獨立載入模型（更高記憶體）。 | `1` |
| `DOCLING_ENABLE_UI` | 在 `/ui` 啟用 Web UI 示範介面。設為 `true` 或 `false`。 | `false` |
| `DOCLING_MAX_PAGES` | 每個文件的最大頁數。 | *（無限制）* |
| `DOCLING_MAX_FILE_SIZE` | 上傳檔案的最大大小（位元組），如 `50000000` 表示約 50 MB。 | *（無限制）* |
| `DOCLING_DEVICE` | 運算裝置：`cpu`、`cuda` 或 `auto`。 | `cpu` |
| `DOCLING_LOCAL_ONLY` | 設為任意非空值（如 `true`）時，禁止所有 HuggingFace 模型下載。適用於離線或隔離網路部署。 | *（未設定）* |
| `DOCLING_DISABLE_USAGE_COUNTS` | 設為 `1` 可停用匿名彙總使用計數。 | *（未設定）* |

**注：** 在 `env` 檔案中，值可用單引號括起，例如 `VAR='value'`。`=` 兩側不要有空格。如更改 `DOCLING_PORT`，請相應更新 `docker run` 命令中的 `-p` 參數。

使用 `env` 檔案的範例：

```bash
cp docling.env.example docling.env
# 編輯 docling.env 設定您的選項，然後：
docker run \
    --name docling \
    --restart=always \
    -v docling-data:/var/lib/docling \
    -v ./docling.env:/docling.env:ro \
    -p 5001:5001 \
    -d hwdsl2/docling-server
```

`env` 檔案以繫結掛載方式傳入容器，每次重啟時自動生效，無需重建容器。

<details>
<summary>也可透過 <code>--env-file</code> 傳入</summary>

```bash
docker run \
    --name docling \
    --restart=always \
    -v docling-data:/var/lib/docling \
    -p 5001:5001 \
    --env-file=docling.env \
    -d hwdsl2/docling-server
```

</details>

<a id="secret-files"></a>

## 金鑰檔案

可透過 `DOCLING_API_KEY_FILE` 從掛載檔案讀取 `X-Api-Key` 憑證。未設定這些輸入時，既有設定維持不變。

請使用相容映像檔及可讀、非空的檔案。對應的直接變數必須完全不設定，包括容器設定或掛載 env 檔案中的空值賦值。請參閱[Compose 範例](examples/compose.secrets.yml)，並在變更憑證來源前展開下方的說明。

檔案來源的驗證金鑰不會儲存在資料卷中。停用檔案模式或降級前，請先設定另一種受支援的憑證來源，以免恢復舊版無驗證行為。 CPU 和 CUDA 映像檔均使用 UID 1001，來源檔案及其父目錄必須允許該使用者存取。

<details>
<summary>設定、輪換與回復舊版</summary>

**設定**

掛載 env 檔案保持原有優先順序。若同時設定對應的直接變數和檔案輸入（即使直接變數為空），或指定空路徑、無效檔案，啟動會在寫入憑證或設定之前終止。

注：若對應直接變數來自 `-e` 或 Compose `environment`，請移除該賦值並重建容器。另一種做法是刪除繫結掛載的 `docling.env` 中的直接賦值，在對應 `_FILE` 變數的賦值前加入相應的 `unset` 命令（例如 `unset DOCLING_API_KEY`），確認容器能看到更新後的檔案再重新啟動。此命令適用於由 shell 讀取執行的繫結掛載檔案；Docker `--env-file` 和 Compose `env_file` 不會執行 shell 命令。容器設定中的舊憑證仍會保留，直到重建容器。

檔案必須可讀、非空且為一般檔案；允許指向一般檔案的符號連結，路徑可含空格。僅移除結尾的 LF/CRLF 序列；拒絕內部換行、單獨 CR、NUL 及其他控制字元。`X-Api-Key` 的值必須使用可列印 ASCII 字元。允許內部空格；上游會去除請求標頭兩端的空格，因此檔案中的首尾空格會被拒絕。不會變更來源檔案權限或擁有者。

使用[可選 Compose secret 覆寫檔案](examples/compose.secrets.yml)，明確設定 `SECRET_FILE_IMAGE` 為相容映像檔、`SECRET_FILE_PATH` 為主機金鑰路徑，並移除直接金鑰賦值。先合併現有 Compose 檔案執行 `config`，檢查後僅重建受影響的服務，保留專案名稱和資料卷。舊映像檔可能忽略新輸入；可選的本機 CPU 建置方法見[英文說明](../README.md#secret-files)。CUDA 部署請使用相符的 CUDA 建置映像檔和原有 CUDA Compose 檔案。

注：CPU 和 CUDA 映像檔均以 UID 1001 執行，必須允許該使用者讀取來源檔案並存取父目錄；獨立 Compose 的繫結式 secret 仍受主機權限限制。

**憑證儲存**

檔案來源的驗證金鑰不會寫入持久化的 `.api_key`；原有金鑰保留，移除檔案模式後可能重新生效。管理命令讀取 `/run/docling-secrets` 中權限為 0600 的啟動快照，目錄權限為 0700。快照在啟動時替換或清除；來源檔案修改或刪除不會改變所回報的執行中金鑰。注：`/run` 不保證位於記憶體中，資料卷備份不包含此執行狀態。

注：檔案模式需要可寫入的私有執行目錄。替換 `/run` 或使用唯讀根檔案系統時，請按服務 UID 準備權限為 0700 的快照目錄；ParseCrate 使用 UID 1001。

上游程序仍可能透過環境變數或參數接收金鑰；`_FILE` 不提供加密。

請在容器資料之外，另外備份外部金鑰來源。

**輪換與回復舊版**

輪換在啟動時生效。確認容器能看到新內容後重新啟動，並更新相關用戶端使用的憑證；容器環境設定或掛載變更需要重建容器。原子替換主機繫結檔案可能保留舊 inode，此時需重建受影響的容器。降級前先設定舊映像檔支援的直接或已儲存憑證，並驗證正確、錯誤和缺少憑證的受保護請求。保留資料卷和備份。

**相容性**

CI 已針對受測映像檔變體完成映像檔建置、身分驗證及獨立 Docker Compose 金鑰掛載檢查。未驗證 Podman、rootless 模式（容器引擎以一般使用者身分執行）、Podman Compose、Swarm、Kubernetes 或 GPU 加速。

</details>

## 使用 docker-compose

```bash
cp docling.env.example docling.env
# 按需編輯 docling.env，然後：
docker compose up -d
docker logs docling
```

範例 `docker-compose.yml`（已包含在專案中）：

```yaml
services:
  docling:
    image: hwdsl2/docling-server
    container_name: docling
    restart: always
    ports:
      - "5001:5001/tcp"  # 如使用主機反向代理，改為 "127.0.0.1:5001:5001/tcp"
    volumes:
      - docling-data:/var/lib/docling
      - ./docling.env:/docling.env:ro

volumes:
  docling-data:
    name: docling-data
```

> [!NOTE]
> 如需面向公網部署，請使用[反向代理](#使用反向代理)啟用 HTTPS。同時，請將 `docker-compose.yml` 中的 `"5001:5001/tcp"` 改為 `"127.0.0.1:5001:5001/tcp"`，以防止未加密連接埠被直接存取。

## API 參考

新的持久化安裝需要 API 金鑰。取得金鑰以用於以下範例：

```bash
parse_api_key="$(docker exec docling docling_manage --getkey)"
```

如果已停用 API 金鑰驗證，請省略 `X-Api-Key` 標頭。

### 透過 URL 轉換文件

```
POST /v1/convert/source
Content-Type: application/json
```

**參數：**

| 參數 | 類型 | 必填 | 說明 |
|---|---|---|---|
| `sources` | 陣列 | ✅ | 來源物件陣列。每個物件包含 `kind`（`"http"`）和 `url`（要取得的 URL）。 |

**範例：**

```bash
curl -X POST http://您的伺服器IP:5001/v1/convert/source \
    -H "X-Api-Key: $parse_api_key" \
    -H "Content-Type: application/json" \
    -d '{"sources": [{"kind": "http", "url": "https://arxiv.org/pdf/2501.17887"}]}'
```

使用 API 金鑰認證：

```bash
curl -X POST http://您的伺服器IP:5001/v1/convert/source \
    -H "X-Api-Key: $parse_api_key" \
    -H "Content-Type: application/json" \
    -d '{"sources": [{"kind": "http", "url": "https://arxiv.org/pdf/2501.17887"}]}'
```

### 上傳檔案轉換

```
POST /v1/convert/file
Content-Type: multipart/form-data
```

**範例：**

```bash
curl -X POST http://您的伺服器IP:5001/v1/convert/file \
    -H "X-Api-Key: $parse_api_key" \
    -F "files=@document.pdf"
```

### 非同步轉換

對於大型文件，使用非同步端點以避免逾時：

```
POST /v1/convert/source/async    → 回傳 task_id
GET  /v1/status/poll/{task_id}   → 查詢任務狀態
GET  /v1/result/{task_id}        → 取得結果
```

### 健康檢查

```
GET /health    → 存活檢查（始終回傳 200）
GET /ready     → 就緒檢查（模型載入完成前回傳 503）
```

### 版本資訊

```
GET /version
```

回傳 docling、docling-serve 和 docling-core 版本。

### 互動式 API 文件

可在以下位址存取互動式 Swagger UI：

```
http://您的伺服器IP:5001/docs
```

**注：** API 金鑰認證使用 `X-Api-Key` 標頭（不是 `Authorization: Bearer`）。健康檢查、版本和文件端點（`/health`、`/ready`、`/version`、`/docs`）不需要 API 金鑰。

## 持久化資料

所有執行階段資料儲存在 Docker 資料卷（容器內的 `/var/lib/docling`）中：

```
/var/lib/docling/
├── .port               # 目前連接埠（供 docling_manage 使用）
├── .server_addr        # 快取的伺服器 IP（供 docling_manage 使用）
└── hub/                # HuggingFace Hub 快取（執行階段下載的模型）
```

**注：** 文件轉換模型（版面分析、表格結構、OCR）已內建在 Docker 映像中，無需另外下載。Docker 資料卷僅儲存執行階段資料。

## 管理伺服器

在執行中的容器內使用 `docling_manage` 來檢視和管理伺服器。

**顯示伺服器資訊：**

```bash
docker exec docling docling_manage --showinfo
```

**列出支援的格式：**

```bash
docker exec docling docling_manage --showformats
```

**下載/更新模型：**

```bash
docker exec docling docling_manage --downloadmodels
```

**顯示版本資訊：**

```bash
docker exec docling docling_manage --version
```

## 支援的格式

**輸入格式：**

| 格式 | 副檔名 |
|---|---|
| PDF | `.pdf` |
| Microsoft Word | `.docx` |
| Microsoft PowerPoint | `.pptx` |
| Microsoft Excel | `.xlsx` |
| HTML | `.html`、`.htm` |
| Markdown | `.md` |
| LaTeX | `.tex` |
| AsciiDoc | `.adoc`、`.asciidoc` |
| CSV | `.csv` |
| 圖片 | `.png`、`.jpg`、`.jpeg`、`.tiff`、`.bmp`、`.gif` |

**輸出格式：**

| 格式 | 說明 |
|---|---|
| Markdown | 結構化 Markdown，包含表格 |
| JSON | 完整文件結構的 JSON |
| HTML | 轉譯後的 HTML 輸出 |
| 文字 | 純文字擷取 |
| DocTags | Docling 的內部標籤格式 |

輸出格式透過 API 按請求控制。請參閱 `/docs` 上的互動式 API 文件了解完整請求選項。

## 保護你的伺服器

如果你的 ParseCrate 伺服器可從公用網際網路存取 —— 即使只是短暫可達 —— 也請至少採取以下保護措施。ParseCrate 接受上傳的文件並進行 CPU/GPU 密集型解析，未做防護的介面可能遭受資源濫用和資料洩露。

**1. 使用 API 金鑰。** 掛載 `/var/lib/docling` 資料卷的新安裝會自動產生 API 金鑰。可用 `docker exec docling docling_manage --showkey` 查看；腳本中可用 `docker exec docling docling_manage --getkey`。沒有金鑰的既有安裝會保持開放以相容舊行為；也可以在 `env` 檔案中設定 `DOCLING_API_KEY` 手動啟用驗證。轉換和分塊 API 請求必須包含 `X-Api-Key: <key>`。健康檢查、版本和文件端點無需金鑰即可存取。

```bash
# 產生 32 位元組的隨機金鑰
openssl rand -hex 32
```

**2. 在反向代理後方時繫結到 localhost。** 將 `-p 5001:5001` 替換為 `-p 127.0.0.1:5001:5001`（或在 `docker-compose.yml` 中將 `"5001:5001/tcp"` 改為 `"127.0.0.1:5001:5001/tcp"`），使未加密連接埠無法從主機外部直接存取。

**3. 限制上傳大小。** 文件檔案可能很大。在 `env` 檔案中設定 `DOCLING_MAX_FILE_SIZE`（例如 `DOCLING_MAX_FILE_SIZE=50000000` 約為 50 MB），並設定反向代理強制相同限制（例如 nginx `client_max_body_size 50M;`），從而限制單一請求佔用的磁碟和記憶體。

**4. 注意日誌等級。** `DOCLING_LOG_LEVEL=DEBUG` 可能會將文件內容寫入日誌。在共用系統上請保持 `INFO` 或更高等級。

**5. 瀏覽器呼叫時在代理處啟用 CORS。** 本伺服器預設不設定 `Access-Control-Allow-Origin` 回應標頭；若需在不同來源的網頁中直接呼叫本 API，請在反向代理處新增 CORS 標頭。

**6. 考慮限流。** 在伺服器前部署限流（如 nginx `limit_req_zone`、Caddy `rate_limit`），限制每個用戶端 IP 的並行文件轉換請求數。

## 使用反向代理

如需面向公網部署，可在文件解析伺服器前置反向代理處理 HTTPS 終止。在本機或可信網路中使用無需 HTTPS，但將 API 端點暴露在公網時建議啟用 HTTPS。

從反向代理存取 ParseCrate 容器時使用以下位址之一：

- **`docling:5001`** — 如果反向代理作為容器執行在與 ParseCrate 伺服器**同一 Docker 網路**中（例如定義在同一 `docker-compose.yml` 中）。
- **`127.0.0.1:5001`** — 如果反向代理執行在**主機上**且連接埠 `5001` 已發布（預設 `docker-compose.yml` 會發布該連接埠）。

**使用 [Caddy](https://caddyserver.com/docs/)（[Docker 映像](https://hub.docker.com/_/caddy)）的範例**（自動 Let's Encrypt TLS，反向代理在同一 Docker 網路中）：

`Caddyfile`：
```
docling.example.com {
  reverse_proxy docling:5001
}
```

**使用 nginx 的範例**（反向代理執行在主機上）：

```nginx
server {
    listen 443 ssl;
    server_name docling.example.com;

    ssl_certificate     /path/to/cert.pem;
    ssl_certificate_key /path/to/key.pem;

    location / {
        proxy_pass         http://127.0.0.1:5001;
        proxy_set_header   Host $host;
        proxy_set_header   X-Real-IP $remote_addr;
        proxy_set_header   X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header   X-Forwarded-Proto $scheme;
        proxy_read_timeout 300s;
    }
}
```

## 更新 Docker 映像

如需更新 Docker 映像和容器，首先[下載](#下載)最新版本：

```bash
docker pull hwdsl2/docling-server
```

如果映像已是最新版本，您將看到：

```
Status: Image is up to date for hwdsl2/docling-server:latest
```

否則將下載最新版本。刪除並重新建立容器：

```bash
docker rm -f docling
# 然後使用相同的資料卷和連接埠重新執行快速開始中的 docker run 命令。
```

您的執行階段資料將保留在 `docling-data` 資料卷中。

## 與其他 AI 服務搭配使用

ParseCrate 可作為更廣泛的自託管 AI 設定中的文件轉換服務。

如需完整和輕量級 Docker Compose 技術堆疊、手動 `docker run` 範例，以及結合 SpeakCrate、EmbedCrate、GatewayCrate、InferCrate、ParseCrate 和 UplinkCrate 的語音/RAG/MCP 流水線範例，請參閱 [Self-Hosted AI Stack](https://github.com/hwdsl2/self-hosted-ai-stack/blob/main/docs/README-zh-Hant.md)。

**相關 AI 服務：**

- **語音：** [ScribeCrate](https://github.com/hwdsl2/scribecrate/blob/main/docs/README-zh-Hant.md)、[SpeakCrate](https://github.com/hwdsl2/speakcrate/blob/main/docs/README-zh-Hant.md)
- **文件與檢索：** [EmbedCrate](https://github.com/hwdsl2/embedcrate/blob/main/docs/README-zh-Hant.md)
- **模型與閘道：** [InferCrate](https://github.com/hwdsl2/infercrate/blob/main/docs/README-zh-Hant.md)、[GatewayCrate](https://github.com/hwdsl2/gatewaycrate/blob/main/docs/README-zh-Hant.md)、[UplinkCrate](https://github.com/hwdsl2/uplinkcrate/blob/main/docs/README-zh-Hant.md)

## 使用計數

此映像使用公開的 GitHub Release 資源下載次數進行匿名彙總使用計數。計數是近似值，不代表唯一使用者或活躍安裝。映像不會傳送遙測負載，也不會使用私有收集器。僅當伺服器成功啟動且掛載了 `/var/lib/docling` 卷後，才會以盡力而為方式計數；當該持久化安裝首次執行不同映像建置時，也會再次計數。若要退出，請設定 `DOCLING_DISABLE_USAGE_COUNTS=1`。

## 技術細節

- 基礎映像：`ghcr.io/docling-project/docling-serve-cpu:latest`（CentOS Stream 9），CUDA：`ghcr.io/docling-project/docling-serve:latest`
- 文件解析引擎：[IBM Docling](https://github.com/docling-project/docling) 搭配 [Docling Serve](https://github.com/docling-project/docling-serve) API
- API：RESTful `/v1/convert/*` 和 `/v1/chunk/*` 端點（由 FastAPI/Uvicorn 提供）
- 模型：版面分析、表格結構辨識、OCR — 已內建在映像中
- 資料目錄：`/var/lib/docling`（Docker 資料卷，用於執行階段資料）
- 認證：可選的 `X-Api-Key` 標頭（健康檢查/版本端點不受限）

## 授權條款

**注：** 預建置映像中包含的軟體元件（如 IBM Docling 及其相依性）均受各自版權持有者所選授權條款約束。使用預建置映像時，使用者有責任確保其使用方式符合映像內所有軟體的相關授權條款要求。

版權所有 (C) 2026 Lin Song   
本作品採用 [MIT 授權條款](https://opensource.org/licenses/MIT)授權。

**Docling** 和 **Docling Serve** 版權歸 International Business Machines（2024）所有，依據 [MIT 授權條款](https://github.com/docling-project/docling/blob/main/LICENSE) 散布。

本專案是 IBM Docling 的獨立 Docker 封裝，與 International Business Machines (IBM) 無關聯，未獲其背書或贊助。
