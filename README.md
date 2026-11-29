# vLLM Docker（RTX 5060 Ti 16G + RTX 3060 8G）

使用官方 [vllm-project/vllm](https://github.com/vllm-project/vllm) 的 `vllm/vllm-openai` 映像，針對一張 16G 加一張 8G 的異質雙卡環境設計。

## 設計想法

- 兩張卡 VRAM 不同、架構不同（Blackwell sm_120 / Ampere sm_86），且沒有 P2P。Tensor parallel 會被 8G 那張卡拖住，所以預設**每張卡各跑一個獨立服務**。
- 已設定 `NCCL_P2P_DISABLE=1`。

## 需求

- Windows（Docker Desktop + WSL2）或 Linux，已安裝 NVIDIA 驅動與 NVIDIA Container Toolkit。
- 驅動需支援 CUDA 12.8 以上（5060 Ti 需要）。

## 快速開始

```bash
cp .env.example .env              # 依需求編輯
./vllm.sh check                   # 確認 GPU 編號與現有容器
./vllm.sh up dual                 # 先停掉其他 profile，再啟動並跟隨 log
./vllm.sh test 8000               # 測試 API
./vllm.sh down                    # 全部停止
```

等同於下列 `docker compose` 指令：
```powershell
Copy-Item .env.example .env       # 依需求編輯
docker run --rm --gpus all ubuntu nvidia-smi -L   # 確認 GPU 編號
docker compose --profile dual up -d
```

## Profiles

| Profile | 說明 | Port | 預設模型 |
|---|---|---|---|
| `main` | 只用 5060 Ti | 8000 | `Qwen/Qwen3-14B-AWQ`（context 16k） |
| `small` | 只用 3060 | 8001 | `Qwen/Qwen3-4B-AWQ`（context 8k） |
| `dual` | `main` + `small` 同時跑 | 8000 / 8001 | 同上 |
| `pp` | 實驗：Pipeline parallel 跨兩張卡 | 8000 | `Qwen/Qwen3-32B-AWQ`（context 4k） |

`pp` 與 `main` 共用 port 8000，不要同時啟動。`pp` 記憶體很緊、速度較慢，且 `PP_PARTITION`（預設 `42,22`，依序對應 `GPU_5060TI`、`GPU_3060`）要依模型層數調整。

## 呼叫 API

服務名稱（`model`）分別為 `main`、`small`、`pp`。

```powershell
curl.exe http://localhost:8000/v1/chat/completions `
  -H "Content-Type: application/json" `
  -d '{\"model\":\"main\",\"messages\":[{\"role\":\"user\",\"content\":\"你好\"}]}'
```

## 設定（`.env`）

| 變數 | 預設 | 說明 |
|---|---|---|
| `HF_TOKEN` | 空 | 只有 gated 模型需要 |
| `GPU_5060TI` / `GPU_3060` | `0` / `1` | 依 `nvidia-smi -L` 的編號調整 |
| `MAIN_MODEL` / `MAIN_MAX_LEN` / `MAIN_PORT` | 見上表 | 5060 Ti 服務 |
| `SMALL_MODEL` / `SMALL_MAX_LEN` / `SMALL_PORT` | 見上表 | 3060 服務 |
| `MAIN_GPU_UTIL` / `SMALL_GPU_UTIL` | `0.90` / `0.88` | `--gpu-memory-utilization` |
| `MAIN_MAX_SEQS` / `SMALL_MAX_SEQS` | `16` / `8` | `--max-num-seqs` |
| `MAIN_EXTRA_ARGS` / `SMALL_EXTRA_ARGS` / `PP_EXTRA_ARGS` | 空 | 附加 vLLM 參數 |
| `PP_MODEL` / `PP_MAX_LEN` / `PP_PARTITION` | 見上 | `pp` profile |
| `VLLM_IMAGE` | `vllm/vllm-openai:latest` | 可指定版本標籤 |

模型快取存放在 `hf-cache` volume。

## 疑難排解

- **OOM / 啟動失敗**：調低 `*_MAX_LEN`、`*_MAX_SEQS` 或 `*_GPU_UTIL`，或改用更小的量化模型。
- **`no kernel image` / 不支援 sm_120**：更新 NVIDIA 驅動，並使用較新的 vLLM 映像。
- **`WSL environment detected but no adapters were found`**：Docker 看不到 GPU，檢查 Windows 驅動與 Docker Desktop 的 WSL2 後端設定。
- **看日誌**：`docker compose --profile dual logs -f`
- **停止**：`docker compose --profile dual down`
