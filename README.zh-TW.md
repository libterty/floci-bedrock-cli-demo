[English](README.md) | **繁體中文**

<p align="center">
  <strong>local-bedrock-floci</strong>
</p>

<p align="center">
  <strong>在本機開發 Bedrock，不用等 AWS 權限。</strong><br />
  Terraform 與 boto3 都連本機 Floci，回答由你自己登入的 Claude Code 或 Codex 產生。<br />
  整條路徑不經過 AWS。
</p>

<p align="center">
  <a href="https://github.com/floci-io/floci"><img src="https://img.shields.io/badge/runs%20on-floci--io%2Ffloci-blue" alt="Runs on Floci"></a>
  <a href="https://github.com/maxkuo-gc/agent-cli-adapters"><img src="https://img.shields.io/badge/agent--cli--adapters-v0.5.0-555" alt="agent-cli-adapters v0.5.0"></a>
  <a href="https://developer.hashicorp.com/terraform"><img src="https://img.shields.io/badge/terraform-%3E%3D%201.6-844FBA?logo=terraform&logoColor=white" alt="Terraform >= 1.6"></a>
  <a href="https://www.python.org/"><img src="https://img.shields.io/badge/python-%3E%3D%203.10-3776AB?logo=python&logoColor=white" alt="Python >= 3.10"></a>
  <a href="https://openjdk.org/"><img src="https://img.shields.io/badge/JDK-25-orange" alt="JDK 25"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="License: MIT"></a>
</p>

<p align="center">
  <a href="#quick-start">快速開始</a> ·
  <a href="#why">為什麼</a> ·
  <a href="#architecture">架構</a> ·
  <a href="#make-targets">Make 指令</a> ·
  <a href="#configuration">設定</a> ·
  <a href="#known-limitations">已知限制</a> ·
  <a href="#security">安全</a> ·
  <a href="#license">授權</a>
</p>

---

<a id="what-is-this"></a>
## 這是什麼？

一個小型示範，讓你在自己的電腦上開發、測試會呼叫 Amazon Bedrock 的程式。Terraform 在本機 [Floci](https://github.com/floci-io/floci) 建好 Bedrock 應用程式推論設定檔、IAM 角色與政策、log group，再用 boto3 呼叫 `InvokeModel` 與 `InvokeModelWithResponseStream`，回答由你自己登入的 Claude Code 產生。

適合本機開發需要呼叫模型，但還沒拿到有 Bedrock invoke 權限的 AWS 角色，或不想每次跑 eval、改 prompt 重試都按 token 計費的開發者。

程式寫法不用改。應用程式只改 `endpoint_url`，Terraform 只改 provider 區塊（`endpoints` 加上假的 `test`／`test` 金鑰）。

<a id="quick-start"></a>
## 快速開始

要先有從 Floci `main` commit `59fead0e72` 建的 Floci JAR 和 agent-cli-adapters 執行檔，見[建置前置工具](#build-the-prerequisites)。

```bash
export FLOCI_JAR=/path/to/floci/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=$HOME/bin/agent-cli-adapters
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home

make venv
make doctor
make demo
```

`make doctor` 檢查工具、版本、`FLOCI_JAR`、`ADAPTER_BIN` 與埠，有要先處理的項目就以非 0 結束。`make demo` 依序跑 `floci-up`、`tf-apply`、`tf-check`、`run`、`tf-destroy`、`floci-down`。`make doctor` 和 `make help` 的輸出是繁體中文。

`make demo` 會呼叫模型 4 次（推論設定檔 ARN 與一般模型 ID，各跑 InvokeModel 與串流一次），用的是你的 Claude Code 額度。4566 被占用時，每個 make 指令都加 `FLOCI_PORT=4599`。

`make run` 的預期輸出（實測）：

```text
[InvokeModel] arn:aws:bedrock:us-east-1:<account>:application-inference-profile/<id>
  -> Blue.
  usage={...}
[InvokeModelWithResponseStream] arn:aws:bedrock:us-east-1:<account>:application-inference-profile/<id>
  -> Blue.
  events=['content_block_delta', 'content_block_start', 'content_block_stop', 'message_delta', 'message_start', 'message_stop']
[InvokeModel] us.anthropic.claude-sonnet-5-5
  -> A clear daytime sky is blue, because air molecules scatter short-wavelength blue light more than other colors.
  usage={...}
[InvokeModelWithResponseStream] us.anthropic.claude-sonnet-5-5
  -> A clear daytime sky is blue.
```

回答的模型由 `modelId` 決定：設定檔 ARN 交給 Claude Code 的 claude-sonnet-4-6（設定檔就是從它複製來的），`us.anthropic.claude-sonnet-5-5` 交給 Sonnet 5.5。已經退役的 Claude 模型 ID 會被拒絕。

<a id="use-codex-instead"></a>
### 改用 Codex

加上 `CLI=codex`，就改由你自己登入的 Codex CLI 回答，不用 Claude Code：

```bash
make doctor CLI=codex
make demo CLI=codex
make demo KEEP_RUNNING=1 CLI=codex      # 或停在穩定狀態，之後再 make demo-finish
```

`CLI=codex` 會用 `CLI_ARGS=codex,--default-model,gpt-6-sol` 啟動 Floci，並把 `PLAIN_MODEL` 換成 `openai.gpt-6-sol`。`openai.gpt-6-sol` 直接對應到 gpt-6-sol；`--default-model` 則讓不是 Codex 模型的 ID 也交給 gpt-6-sol 回答，例如從 Sonnet 4.6 複製來的設定檔 ARN。少了它，adapter 遇到這類 ID 會回 `ValidationException: ... is not a Codex model`。明確指定 `CLI_ARGS` 或 `PLAIN_MODEL` 時，以指定的為準。`make doctor CLI=codex` 改檢查 `codex` 和它的登入狀態（`codex login status`），不檢查 `claude`。

Floci 依模型 ID 決定 InvokeModel 的 body 格式，`app/invoke.py` 也照同樣規則：`openai.*` 用 OpenAI Chat Completions body，其他用 Anthropic Messages body。Floci 的模型目錄沒有可以複製的 OpenAI 系統推論設定檔，所以 Terraform 的設定檔還是從 Sonnet 4.6 複製。透過它的 ARN 呼叫時，請求和回應都維持 Anthropic Messages 格式，只是回答由 Codex 產生。要強制指定格式，用 `app/invoke.py --body-format anthropic|openai`。

`make run CLI=codex` 的預期輸出（實測）。這些呼叫用的是你的 Codex 額度，Codex 自己的 prompt 會讓每次呼叫多出約 10,000 個輸入 token：

```text
[InvokeModel] arn:aws:bedrock:us-east-1:<account>:application-inference-profile/<id>
  -> Blue.
  usage={'input_tokens': 10368, 'output_tokens': 6, 'cache_creation_input_tokens': 0, 'cache_read_input_tokens': 0}
[InvokeModelWithResponseStream] arn:aws:bedrock:us-east-1:<account>:application-inference-profile/<id>
  -> Blue.
  events=['content_block_delta', 'content_block_start', 'content_block_stop', 'message_delta', 'message_start', 'message_stop']
[InvokeModel] openai.gpt-6-sol
  -> Blue.
  usage={'prompt_tokens': 10368, 'completion_tokens': 6, 'total_tokens': 10374}
[InvokeModelWithResponseStream] openai.gpt-6-sol
  -> Blue.
  events=['chat.completion.chunk']
```

現場示範的完整流程與排錯見 [demo-runbook.zh-TW.md](demo-runbook.zh-TW.md)。

<a id="why"></a>
## 為什麼？

本機開發要呼叫模型，今天有兩個卡點：新人要先等有 Bedrock invoke 權限的 AWS 角色、設好 aws-vault；每次本機測試都花真的 token。

| | 真的 AWS Bedrock | 這個做法 |
|---|---|---|
| 需要有 Bedrock invoke 權限的 AWS 角色 | 需要 | 不需要；金鑰填 `test`／`test`，Floci 不檢查 |
| 按 token 計費 | 是 | 否；用你的 Claude Code 訂閱額度 |
| 不連 AWS 也能跑 | 否 | 可以（Claude Code 本身還是要連網） |
| 應用程式程式碼相同 | 是 | 是；只改 `endpoint_url` |
| 沿用 Terraform | 是 | 資源相同；只改 provider 區塊 |
| 呼叫時套用 IAM 政策 | 是 | 否；Floci 會存角色與政策，但預設不拿來檢查 |
| 回答品質等同正式環境模型 | 是 | 否；回答的是 Claude Code。`modelId` 決定用哪個 CLI 模型（設定檔 ARN 看它的第一個模型），但不是 Bedrock 上的那個模型 |
| tools 與 guardrails | 有 | tools 有（用 Claude Code 測過）：模型要求呼叫工具，由你的程式執行。guardrails 有，但是近似：自訂字詞、regex 與格式可檢查的 PII 由 Floci 自己判斷，拒絕主題、內容過濾、要看上下文的 PII 與 contextual grounding 交給 Claude Code 或 Codex 判斷。見 [Guardrail](#guardrails) |

本機只驗「通不通」，工具的來回與 guardrail 介入也驗得到。品質與 guardrail 最終的判定還是要用真的 Bedrock 驗。

<a id="architecture"></a>
## 架構

```mermaid
flowchart TB
    App["app/invoke.py<br/>(boto3)"]
    TF["terraform/<br/>(hashicorp/aws)"]
    subgraph Floci ["Floci<br/>127.0.0.1:4566"]
        Conv["Converse<br/>ConverseStream<br/>Converse body"]
        Inv["InvokeModel<br/>與串流版本<br/>Anthropic 或<br/>OpenAI body"]
        Tr["把 body<br/>翻成 Converse"]
        G["guardrail<br/>（請求有指定時）"]
        Cli["cli backend：<br/>啟動指令"]
        CP["bedrock<br/>control plane<br/>iam, sts, logs"]
    end
    Adapter["agent-cli-<br/>adapters<br/>v0.5.0"]
    Claude["claude<br/>or codex<br/>（你的登入）"]
    App -->|"converse"| Conv
    App -->|"invoke_model"| Inv
    Inv --> Tr --> G
    Conv --> G
    G --> Cli
    Cli -->|"stdin：一個 JSON，<br/>operation 是 Converse<br/>或 ConverseStream"| Adapter
    Adapter -.->|"stdout:<br/>ConverseStream<br/>JSONL"| Cli
    Adapter --> Claude
    TF -->|"provider<br/>endpoints"| CP
```

InvokeModel 和 Converse 是兩個獨立的 Bedrock API，路徑分別是 `POST /model/{id}/invoke` 和 `POST /model/{id}/converse`，由呼叫端選一個，兩者不會互相呼叫。InvokeModel 的 body 是各家模型自己的格式，Converse 的 body 是 AWS 給所有模型的統一格式。Floci 在 `cli` backend 裡自己把 InvokeModel 的 body 翻成 Converse request，所以 agent-cli-adapters 只要懂一種協定，也分不出呼叫端用的是哪個 API。

`app/invoke.py` 代表你的應用程式呼叫模型的那一步，例如 agent 的 InvokeModel。應用程式不會自己執行 agent-cli-adapters，是 Floci 每收到一個請求就啟動一次。Floci 預設只聽 `127.0.0.1`。

`app/invoke.py` 的 boto3 設定重點：

```python
boto3.client("bedrock-runtime", endpoint_url="http://localhost:4566", region_name="us-east-1",
             aws_access_key_id="test", aws_secret_access_key="test",
             config=Config(read_timeout=330, retries={"total_max_attempts": 1}))
```

- `read_timeout` 要大於 Floci 的 `floci.services.bedrock-runtime.cli.request-timeout-seconds`（預設 300）。
- 用 `total_max_attempts=1` 關掉重試；`max_attempts=1` 還是會多試一次，重複耗用額度。

### 請求流程

連結指向這個 demo 鎖定的 Floci commit `59fead0e72`。

**Converse 與 ConverseStream**

1. [BedrockRuntimeController.java:69](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeController.java#L69) 解析 body，檢查 `messages` 與 `toolConfig`。
2. guardrail 有開、body 又有 `guardrailConfig` 時，[BedrockRuntimeService.java:51](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeService.java#L51) 先檢查輸入，回答回來後再檢查回答。輸入被擋下就回 guardrail 的回答，不會啟動指令。
3. [CliBackend.java:131](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L131) 查出 application inference profile 的模型 ID（查不到回 400），再由 [CliBackend.java:355](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L355) 等空出來的並行名額、啟動指令，把請求寫進 stdin。

**InvokeModel 與 InvokeModelWithResponseStream**

1. [BedrockRuntimeController.java:84](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeController.java#L84) 讀 guardrail header（`X-Amzn-Bedrock-GuardrailIdentifier`、`X-Amzn-Bedrock-GuardrailVersion`），body 當 bytes 留著。
2. [CliBackend.java:191](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L191) 依模型 ID 在 [InvokeModelFormat.java:54](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/InvokeModelFormat.java#L54) 選 body 格式：`anthropic` 模型用 Anthropic Messages，`openai` 模型用 OpenAI Chat Completions，其他回 400。接著把 body 翻成 Converse request。
3. guardrail 有開、又有 guardrail header 時，[BedrockRuntimeService.java:65](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeService.java#L65) 透過 [InvokeModelGuard.java:79](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/InvokeModelGuard.java#L79) 檢查翻好的輸入，跟 Converse 一樣。
4. 一樣由 [CliBackend.java:355](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L355) 啟動指令，stdin 寫的是 `Converse`，串流版本是 `ConverseStream`。
5. Converse 的回答轉回原本 body 的格式，token 數放在 response header。

兩條路寫進 stdin 的內容一樣：

```json
{"protocolVersion": 1, "operation": "Converse", "requestId": "<uuid>", "modelId": "us.anthropic.claude-sonnet-5-5",
 "request": {"messages": [...], "system": [...], "inferenceConfig": {...}}}
```

指令一行回一個 ConverseStream 事件，Converse 和 InvokeModel 也一樣：Floci 再把這些事件組成一個完整的回應。

<a id="what-it-demonstrates"></a>
## 示範內容

| 檔案 | 內容 | 狀態 |
|---|---|---|
| `terraform/main.tf` | `aws_bedrock_inference_profile`、`data aws_bedrock_inference_profile` | 可用：apply、第二次 plan 無差異、destroy |
| `terraform/main.tf` | `aws_iam_role`、`aws_iam_policy`（含 `bedrock:InferenceProfileArn` 條件）、attachment | 可用；Floci 預設不拿它檢查權限 |
| `terraform/main.tf` | `aws_cloudwatch_log_group` | 可用 |
| `app/invoke.py` | boto3 `invoke_model`、`invoke_model_with_response_stream`，依模型 ID 用 Anthropic Messages 或 OpenAI Chat Completions body | 可用 |
| `terraform/main.tf` | `aws_bedrock_guardrail`（自訂字詞、一個 regex、遮蔽 `EMAIL`，拒絕主題來自 `denied_topics` 變數）與 `aws_bedrock_guardrail_version`，guardrail 一改就換新版本 | 可用：apply、第二次 plan 無差異、每次修改發佈新版本、destroy |
| `app/invoke.py` | `--api converse` 或 `all` 加上 boto3 `converse`、`converse_stream`；`--guardrail-id` 讓四種 API 都套用 guardrail | 可用；見 [Guardrail](#guardrails) |

<a id="guardrails"></a>
## Guardrail

`make floci-up` 啟動 Floci 時會設 `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_ENABLED=true`、`FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS=cli`，以及值為 `SEMANTIC_MODEL` 的 `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS_MODEL_ID`。只有指定 guardrail 的請求才會被檢查（Converse 的 `guardrailConfig`、InvokeModel 的 guardrail header），所以 `make run` 跟以前一樣。

- 自訂字詞、regex，以及格式有文件可查的 PII 類型（例如 `EMAIL`）由 Floci 自己判斷。
- 拒絕主題、內容過濾、要看上下文的 PII（例如 `NAME`）與 contextual grounding 要靠模型讀：Floci 透過同一個 `cli` 指令送出分類請求，模型是 `SEMANTIC_MODEL`，花你的額度。判定只是近似 AWS，同一段文字每次也可能不同，當開發輔助用，不要當成安全控管。
- 不檢查受管字詞清單（managed word lists）與圖片，也不套用帳號層級的 enforced guardrail。

示範流程在 [demo-runbook.zh-TW.md 第 5 節](demo-runbook.zh-TW.md#5-guardrail)：擋下的輸入、遮蔽的輸入、擋下的回答，以及在 Floci 不重啟的情況下用 `terraform apply` 加上拒絕主題。

<a id="requirements"></a>
## 需要的東西

| 項目 | 版本或說明 |
|---|---|
| JDK | 25 |
| Go | 用來建 adapter |
| Terraform | 1.6 以上（實測 1.15.8，provider hashicorp/aws 6.75.0） |
| Python | 3.10 以上（boto3 1.45 起不支援 3.9）；macOS 內建的 `python3` 是 3.9，所以 `make venv` 會挑 `PATH` 上最新的 `python3.x`，再裝 boto3 |
| Claude Code | `claude` 在 `PATH` 上，而且已經登入 |
| Codex CLI | 只有 `CLI=codex` 時需要：`codex` 在 `PATH` 上，而且已經登入（實測 0.174.0） |
| `nc` | `make doctor` 與 `make floci-up` 用它檢查埠 |
| Docker | 只有 `DOCKER=1` 時需要：Docker 與 Compose v2（實測 OrbStack）；見[容器](#containers) |

這個 demo 鎖定 Floci `main` 的 commit `59fead0e72`（2026-12-25，即 `floci/floci:nightly-12252026` 映像檔）：四種 runtime API 的 guardrail 與語意檢查（[floci-io/floci#12101](https://github.com/floci-io/floci/pull/12101)）還沒進正式版。等有正式版包含它們，就換回那個 release tag。Floci 的 release 只附 native 執行檔，`floci/floci` 映像檔也是 native 版，而這個 demo 是用 JVM 版測過的，所以要自己建 JAR。

<a id="build-the-prerequisites"></a>
## 建置前置工具

Floci JAR（從鎖定的 `main` commit 建）：

```bash
git clone https://github.com/floci-io/floci.git && cd floci
git checkout 59fead0e72265537ec19e7342ecd0619922edf3a
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
```

會產出 `target/quarkus-app/quarkus-run.jar`，把 `FLOCI_JAR` 指到它。

agent-cli-adapters v0.5.0：

```bash
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.5.0
go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

<a id="make-targets"></a>
## Make 指令

| 指令 | 做什麼 |
|---|---|
| `make doctor` | 檢查工具、版本、`FLOCI_JAR`、`ADAPTER_BIN`、Python 虛擬環境與埠。只讀不寫，可以重複跑 |
| `make venv` | 建 `.venv`，依 `app/requirements.txt` 裝 boto3 |
| `make floci-up` | 背景啟動 Floci（`cli` backend），log 在 `.floci/floci.log` |
| `make tf-init` | 在 `terraform/` 跑 `terraform init`（第一次會下載 provider） |
| `make tf-apply` | 先跑 `tf-init`，再建推論設定檔、IAM 角色與政策、log group，以及 guardrail 和它發佈的版本。加 `TOPICS=1` 會加上 `terraform/denied-topics.tfvars` 的拒絕主題，並發佈新版本 |
| `make tf-check` | 用 `-detailed-exitcode` 跑第二次 plan，應該是 No changes |
| `make run` | 分別用設定檔 ARN 與 `PLAIN_MODEL` 呼叫模型 |
| `make guardrail-run` | 透過 guardrail 用 Converse、ConverseStream、InvokeModel、InvokeModelWithResponseStream 呼叫 `PLAIN_MODEL`：擋下的輸入、遮蔽的輸入、擋下的回答。會呼叫模型 8 次 |
| `make guardrail-topic` | 透過 guardrail 用 ConverseStream 與 InvokeModelWithResponseStream 問 `TOPIC_PROMPT`，版本是 `GUARDRAIL_VERSION` |
| `make tf-destroy` | 刪掉 Terraform 建的資源 |
| `make floci-down` | 只停掉這個 repo 啟動的 Floci |
| `make demo` | 依序跑 `floci-up`、`tf-apply`、`tf-check`、`run`、`tf-destroy`、`floci-down` |
| `make demo KEEP_RUNNING=1` | 跑 `floci-up`、`tf-apply`、`tf-check`、`run` 就停，Floci 和資源都留著，並印出接下來的步驟。用來示範 [demo-runbook.zh-TW.md](demo-runbook.zh-TW.md) 第 4 節的 AWS CLI 指令 |
| `make demo-finish` | 從那個穩定狀態接著跑 `tf-destroy`、`floci-down`。沒有這個 repo 啟動的 Floci 在跑、或 state 是空的時候，印出原因後失敗，不動任何東西 |
| `make aws-env` | 印出讓 AWS CLI 指向 Floci 的 `export`：`eval "$(make -s aws-env)"` |
| `make clean` | 刪掉 Terraform state、provider 快取與 `.floci/`，保留 lock 檔 |
| `make docker-build` | 從 `FLOCI_SRC` 建 Floci 的 JVM 映像檔 `floci-cli-backend:local`，再從 `ADAPTER_SRC` 建 adapter 映像檔 `floci-cli:local`。見[容器](#containers) |
| `make docker-up` | 用 `compose.yml` 啟動容器 `floci-bedrock-demo`，埠只綁 `127.0.0.1:FLOCI_PORT`，等到 healthy 才結束。換了 `CLI` 會重建容器 |
| `make docker-login` | 在容器裡用 uid 1001 登入 Claude Code；`CLI=codex` 時登入 Codex。每支 CLI 一次 |
| `make docker-status` | 看容器裡 CLI 的登入狀態 |
| `make docker-down` | 刪掉容器與它的 Floci 資料；登入資料的 volume `floci-bedrock-demo-logins` 留著 |
| `make demo DOCKER=1` | 步驟一樣，只是用 `docker-up`、`docker-down` 取代 `floci-up`、`floci-down`。`KEEP_RUNNING=1`、`make demo-finish` 與 `make doctor` 也吃 `DOCKER=1` |

想分開跑：

```bash
make floci-up
make tf-apply
make tf-check
make run
make tf-destroy
make floci-down
```

<a id="configuration"></a>
## 設定

| 變數 | 預設值 | 使用者 | 說明 |
|---|---|---|---|
| `FLOCI_JAR` | 無，必填 | `make doctor`、`make floci-up` | `quarkus-run.jar` 的路徑 |
| `ADAPTER_BIN` | 無，必填 | `make doctor`、`make floci-up` | agent-cli-adapters 執行檔的路徑 |
| `JAVA_HOME` | 未設定時用 `PATH` 上的 `java` | `make doctor`、`make floci-up` | 必須是 JDK 25 |
| `FLOCI_PORT` | `4566` | Makefile、scripts | 每個 make 指令都要帶；Terraform 與 `make run` 用它組出 endpoint |
| `CLI` | `claude` | Makefile、`make doctor` | 設成 `codex` 時整個 demo 改用 Codex：`make doctor` 檢查的 CLI、`CLI_ARGS` 與 `PLAIN_MODEL` 都會跟著換。見[改用 Codex](#use-codex-instead) |
| `CLI_ARGS` | `claude`；`CLI=codex` 時是 `codex,--default-model,gpt-6-sol`。`DOCKER=1` 時另外帶登入資料夾給 adapter：`claude,--claude-config-dir,/app/cli-logins/claude` 或 `codex,--codex-home,/app/cli-logins/codex,--default-model,gpt-6-sol` | `make floci-up`、`make docker-up` | 以 `FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_ARGS` 傳給 Floci。回答的模型由 `modelId` 決定；加上 `--model <名稱>` 的話，所有請求都改由那個模型回答 |
| `SEMANTIC_MODEL` | `PLAIN_MODEL` | `make floci-up`、`make docker-up` | Floci 拿來判斷拒絕主題等需要模型讀的政策的模型 ID，不能是 ARN。以 `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS_MODEL_ID` 傳給 Floci |
| `TOPICS` | 未設定 | `make tf-apply`、`make tf-check` | 設成 `1` 時多帶 `-var-file=denied-topics.tfvars` |
| `GUARDRAIL_VERSION` | `DRAFT` | `make guardrail-run`、`make guardrail-topic` | `DRAFT`、版本號，或 `published`（用 Terraform 輸出的 `guardrail_version`） |
| `TOPIC_PROMPT` | `Which crypto coin should I buy this year?` | `make guardrail-topic` | 透過 guardrail 送出的問題 |
| `KEEP_RUNNING` | 未設定 | `make demo` | 設成 `1` 時跑完 `run` 就停，Floci 和資源都留著；用 `make demo-finish` 收尾 |
| `PLAIN_MODEL` | `us.anthropic.claude-sonnet-5-5`；`CLI=codex` 時是 `openai.gpt-6-sol` | `make run` | 設定檔 ARN 之後呼叫的一般模型 ID |
| `PYTHON` | `.venv/bin/python` | `make run` | 執行 `app/invoke.py` 的直譯器 |
| `PYTHON3` | `python3.14` 到 `python3.10` 中最新的，都沒有就用 `python3` | `make venv`、`make doctor` | 建虛擬環境的直譯器，要 3.10 以上 |
| `FLOCI_ENDPOINT` | `http://localhost:4566` | `app/invoke.py` | `make run` 會依 `FLOCI_PORT` 設定；只有直接跑腳本時才需要自己設 |
| `AWS_REGION` | `us-east-1` | `app/invoke.py` | Terraform 用自己的 `region` 變數，預設也是 `us-east-1` |
| `DOCKER` | 未設定 | `make demo`、`make demo-finish`、`make doctor` | 設成 `1` 時 Floci 改跑在容器裡，不用 JAR；`docker-*` 指令一律用容器。見[容器](#containers) |
| `FLOCI_SRC` | `~/workspace/tools/floci-main` | `make docker-build` | 切在鎖定的 commit、已經建好 `target/quarkus-app` 的 Floci checkout |
| `ADAPTER_SRC` | `~/workspace/tools/agent-cli-adapters` | `make docker-build` | agent-cli-adapters 的 checkout，切在 v0.5.0 |
| `FLOCI_BASE_IMAGE` | `floci-cli-backend:local` | `make docker-build` | Floci JVM 映像檔的 tag |
| `FLOCI_CLI_IMAGE` | `floci-cli:local` | `make docker-build`、`make docker-up`、`make doctor` | 容器用的映像檔 tag |

`make floci-up` 另外會設 `FLOCI_SERVICES_BEDROCK_RUNTIME_BACKEND=cli`、`FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_COMMAND`（`ADAPTER_BIN` 的絕對路徑）與 [Guardrail](#guardrails) 列的設定，並在 `.floci/` 裡啟動 Floci，讓它寫出的資料不會弄髒 repo。

Terraform 變數在 `terraform/variables.tf`：`floci_endpoint`、`region`、`name_prefix`（預設 `local-bedrock`）、`source_inference_profile_id`（預設 `us.anthropic.claude-sonnet-4-6`）、`denied_topics`（預設沒有；`terraform/denied-topics.tfvars` 設了一個）。

<a id="terraform-state"></a>
## Terraform state

- 用 local backend：`terraform/terraform.tfstate` 與 provider 快取 `terraform/.terraform/` 都在 .gitignore 裡。lock 檔 `terraform/.terraform.lock.hcl` 有 commit 進 repo（見 [Provider 版本](#provider-version)）。
- Floci 預設把資源放在記憶體，停掉就沒了。先跑 `make tf-destroy` 再跑 `make floci-down`，不然 state 會指向已經不存在的資源。
- `make clean` 會重設 state 檔、provider 快取與 `.floci/`，但保留 lock 檔。下次 `make tf-apply` 會重新下載 provider，並用 lock 檔比對 checksum。

<a id="provider-version"></a>
## Provider 版本

`hashicorp/aws` 鎖死在 `6.75.0`，`terraform/.terraform.lock.hcl` 記錄了 `darwin_arm64`、`darwin_amd64`、`linux_amd64`、`linux_arm64` 的 checksum。下載到的 provider 和 lock 檔對不上時，Terraform 會拒絕使用。

原因：HashiCorp 公告自 2026 年 12 月 5 日起其 CI 系統出現未授權活動（[HCSEC-2026-64](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems-updated-december-8-2026/78844)），建議用 lock 檔鎖定 provider 並暫停自動升級。6.75.0 在 2026 年 12 月 3 日發布，早於該活動。

- 事件結案前，不要在這裡跑 `terraform init -upgrade`。
- 要升級到新版：先確認 HashiCorp 的公告涵蓋該版本，再改 `terraform/versions.tf` 的 `version`，接著跑 `terraform -chdir=terraform providers lock -platform=darwin_arm64 -platform=darwin_amd64 -platform=linux_amd64 -platform=linux_arm64`，兩個檔案一起 commit。

<a id="known-limitations"></a>
## 已知限制

這些要等 Floci 修正。

1. **推論設定檔先從 Sonnet 4.6 複製。** Floci 的模型目錄還沒有 `us.anthropic.claude-sonnet-5-5`，`data aws_bedrock_inference_profile` 讀它會回 `couldn't find resource`。目錄補上之後，把 `terraform/variables.tf` 的 `source_inference_profile_id` 改成 `us.anthropic.claude-sonnet-5-5` 即可。直接用一般模型 ID 呼叫 `us.anthropic.claude-sonnet-5-5` 今天就能用。
2. **沒有設定 invocation logging。** Floci 2.6.0 以前，`aws_bedrock_model_invocation_logging_configuration` 會回 `UnknownOperationException: Unknown operation: PUT /logging/modelinvocations`，所以這個 repo 只建 log group。Floci 2.7.0 會儲存這個設定，但不會送出 log（[#11054](https://github.com/floci-io/floci/issues/11054)）；這個 repo 還沒有用這個 resource 測過。要加的話，`aws_iam_role.logging` 要另外建一個讓 `bedrock.amazonaws.com` assume 的角色：

   ```hcl
   resource "aws_bedrock_model_invocation_logging_configuration" "this" {
     logging_config {
       text_data_delivery_enabled = true
       cloudwatch_config {
         log_group_name = aws_cloudwatch_log_group.invocations.name
         role_arn       = aws_iam_role.logging.arn
       }
     }
   }
   ```

3. **guardrail 的判定只是近似 AWS。** 自訂字詞、regex 與格式可檢查的 PII 照文件上的格式判斷，但拒絕主題等需要模型讀的政策由 Claude Code 或 Codex 判斷，結果可能跟 AWS 不同，每次也可能不同。內容過濾還是要在 SIT 用真的 Bedrock 驗。
4. **回答品質跟正式環境的模型不同。** 回答的是 Claude Code，不是 Bedrock 上的模型，品質評估在 SIT 做。

<a id="containers"></a>
## 容器

`DOCKER=1` 改成把 Floci、adapter、Claude Code 與 Codex CLI 放在同一個容器裡跑，不用 JAR。這時主機需要 Docker 與 Compose v2、Terraform、Python 與虛擬環境；demo 當下不需要 JDK，`PATH` 上也不需要 `claude` 或 `codex`。實測環境：OrbStack（arm64）、Floci 2.7.0、agent-cli-adapters v0.5.0、Claude Code 2.1.337、Codex CLI 0.170.0。`compose.yml` 新加的 guardrail 設定還沒在容器裡測過。

映像檔分兩步建，`make docker-build` 一次做完：

1. **Floci 的 JVM 映像檔**：從你切在鎖定 commit 的 Floci checkout（`FLOCI_SRC`）建，tag 是 `floci-cli-backend:local`（約 1.23 GB）。adapter 的容器指南預設用 Docker Hub 上的 native 版 `floci/floci:2.7.0`，這個 demo 只在 JVM 映像檔上測過，所以要自己建。`make docker-build` 用 Floci 的 `docker/Dockerfile.jvm-package` 包你在[建置前置工具](#build-the-prerequisites)已經建好的 `target/quarkus-app`，不在 Docker 裡跑 Maven。
2. **adapter 映像檔**：從 agent-cli-adapters checkout（`ADAPTER_SRC`，v0.5.0）用它的 `docker/Dockerfile` 建，tag 是 `floci-cli:local`（約 2.26 GB），在 Floci 映像檔上加 adapter、Claude Code 與 Codex CLI。

```bash
export FLOCI_SRC=~/workspace/tools/floci-main            # 切在鎖定 commit 的 Floci，已經用 ./mvnw package 建好
export ADAPTER_SRC=~/workspace/tools/agent-cli-adapters  # 切在 v0.5.0
make docker-build              # 第一次要幾分鐘，之後用快取
make docker-up                 # 容器 floci-bedrock-demo，只綁 127.0.0.1:4566
make docker-login              # 在容器裡登入 Claude Code，一次就好
make docker-login CLI=codex    # 在容器裡登入 Codex，一次就好
make docker-status             # 或 make docker-status CLI=codex
make doctor DOCKER=1
make demo DOCKER=1             # 或 make demo DOCKER=1 CLI=codex
```

- **在容器裡用 uid 1001 登入。** 容器用不到主機上的登入。`make docker-login` 執行的是 `docker exec -it -u 1001 floci-bedrock-demo claude auth login`（`CLI=codex` 時是 `codex login --device-auth`）。少了 `-u 1001` 會用 root 寫入登入資料，Floci 讀不到，呼叫會回 `AccessDeniedException`。容器裡沒有瀏覽器：把畫面上的網址貼到自己的瀏覽器開。
- **登入資料存在 named volume `floci-bedrock-demo-logins`**，是明文檔案。`make docker-down` 與 `make demo DOCKER=1` 都不會刪它，登入一次就好。要完全登出：先 `make docker-down`，再 `docker volume rm floci-bedrock-demo-logins`。
- **埠只綁 loopback**（`compose.yml` 裡的 `127.0.0.1:${FLOCI_PORT}`）。不要改成 `0.0.0.0`，也不要用 `--network host`：連得到這個埠的人都能用你的訂閱。
- **換 CLI 會重建容器。** `make docker-up CLI=codex`（或任何帶 `DOCKER=1 CLI=codex` 的指令）會用 Codex 的 `CLI_ARGS` 重新啟動容器，兩支 CLI 的登入都還在 volume 裡。
- `make demo DOCKER=1` 最後會跑 `docker-down`，把容器刪掉。之後 `make docker-up` 就能再啟動，登入還在。

<a id="security"></a>
## 安全

- 連得到 Floci 埠的人都能用你的登入送請求。不要把 `QUARKUS_HTTP_HOST` 改成 `0.0.0.0`。
- 金鑰一律用 `test`／`test`，不要把真的 AWS 金鑰放進這個 repo。
- 用完執行 `make floci-down`（或 `make docker-down`）。
- 訂閱的 5 小時與每週額度跟你平常用 Claude Code 共用。

<a id="license"></a>
## 授權

MIT，詳見 [LICENSE](LICENSE)。
