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
  <a href="https://github.com/maxkuo-gc/agent-cli-adapters"><img src="https://img.shields.io/badge/agent--cli--adapters-v0.2.2-555" alt="agent-cli-adapters v0.2.2"></a>
  <a href="https://developer.hashicorp.com/terraform"><img src="https://img.shields.io/badge/terraform-%3E%3D%201.6-844FBA?logo=terraform&logoColor=white" alt="Terraform >= 1.6"></a>
  <a href="https://www.python.org/"><img src="https://img.shields.io/badge/python-%3E%3D%203.9-3776AB?logo=python&logoColor=white" alt="Python >= 3.9"></a>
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

要先有從 main 建的 Floci JAR 和 agent-cli-adapters 執行檔，見[建置前置工具](#build-the-prerequisites)。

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
  -> A clear daytime sky is blue, because the atmosphere scatters short-wavelength blue light more than other colors.
  usage={...}
[InvokeModelWithResponseStream] arn:aws:bedrock:us-east-1:<account>:application-inference-profile/<id>
  -> A clear daytime sky is blue.
  events=['content_block_delta', 'content_block_start', 'content_block_stop', 'message_delta', 'message_start', 'message_stop']
[InvokeModel] us.anthropic.claude-sonnet-5-5
  -> A clear daytime sky is blue.
  usage={...}
[InvokeModelWithResponseStream] us.anthropic.claude-sonnet-5-5
  -> A clear daytime sky is blue.
```

<a id="use-codex-instead"></a>
### 改用 Codex

加上 `CLI=codex`，就改由你自己登入的 Codex CLI 回答，不用 Claude Code：

```bash
make doctor CLI=codex
make demo CLI=codex
make demo KEEP_RUNNING=1 CLI=codex      # 或停在穩定狀態，之後再 make demo-finish
```

`CLI=codex` 會用 `CLI_ARGS=codex,--model,gpt-6-sol` 啟動 Floci，並把 `PLAIN_MODEL` 換成 `openai.gpt-6-sol`。明確指定 `CLI_ARGS` 或 `PLAIN_MODEL` 時，以指定的為準。`make doctor CLI=codex` 改檢查 `codex` 和它的登入狀態（`codex login status`），不檢查 `claude`。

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
| 回答品質等同正式環境模型 | 是 | 否；不管 `modelId` 是什麼，都由 Claude Code 的 sonnet 回答 |
| tools 與 guardrails | 有 | 沒有；要在 SIT 用真的 Bedrock 驗 |

本機只驗「通不通」。品質、工具迴圈與內容過濾還是要用真的 Bedrock 驗。

<a id="architecture"></a>
## 架構

```mermaid
flowchart LR
    App["app/invoke.py<br/>(boto3)"]
    TF["terraform/<br/>(hashicorp/aws)"]
    subgraph Floci ["Floci, 127.0.0.1:4566"]
        RT["bedrock-runtime<br/>backend=cli"]
        CP["bedrock control plane<br/>iam, sts, logs"]
    end
    Adapter["agent-cli-adapters<br/>v0.2.2"]
    Claude["claude or codex<br/>(your sign-in)"]
    App -->|"InvokeModel<br/>InvokeModelWithResponseStream"| RT
    RT -->|"stdin: Converse JSON<br/>stdout: ConverseStream JSONL"| Adapter
    Adapter --> Claude
    TF -->|"provider<br/>endpoints"| CP
```

`app/invoke.py` 代表你的應用程式呼叫模型的那一步，例如 agent 的 InvokeModel。應用程式不會自己執行 agent-cli-adapters，是 Floci 每收到一個請求就啟動一次。Floci 預設只聽 `127.0.0.1`。

`app/invoke.py` 的 boto3 設定重點：

```python
boto3.client("bedrock-runtime", endpoint_url="http://localhost:4566", region_name="us-east-1",
             aws_access_key_id="test", aws_secret_access_key="test",
             config=Config(read_timeout=330, retries={"total_max_attempts": 1}))
```

- `read_timeout` 要大於 Floci 的 `floci.services.bedrock-runtime.cli.request-timeout-seconds`（預設 300）。
- 用 `total_max_attempts=1` 關掉重試；`max_attempts=1` 還是會多試一次，重複耗用額度。

<a id="what-it-demonstrates"></a>
## 示範內容

| 檔案 | 內容 | 狀態 |
|---|---|---|
| `terraform/main.tf` | `aws_bedrock_inference_profile`、`data aws_bedrock_inference_profile` | 可用：apply、第二次 plan 無差異、destroy |
| `terraform/main.tf` | `aws_iam_role`、`aws_iam_policy`（含 `bedrock:InferenceProfileArn` 條件）、attachment | 可用；Floci 預設不拿它檢查權限 |
| `terraform/main.tf` | `aws_cloudwatch_log_group` | 可用 |
| `app/invoke.py` | boto3 `invoke_model`、`invoke_model_with_response_stream`，依模型 ID 用 Anthropic Messages 或 OpenAI Chat Completions body | 可用 |

<a id="requirements"></a>
## 需要的東西

| 項目 | 版本或說明 |
|---|---|
| JDK | 25 |
| Go | 用來建 adapter |
| Terraform | 1.6 以上（實測 1.15.8，provider hashicorp/aws 6.75.0） |
| Python | 3.9 以上，`make venv` 會裝 boto3 |
| Claude Code | `claude` 在 `PATH` 上，而且已經登入 |
| Codex CLI | 只有 `CLI=codex` 時需要：`codex` 在 `PATH` 上，而且已經登入（實測 0.174.0） |
| `nc` | `make doctor` 與 `make floci-up` 用它檢查埠 |

Floci 最新正式版 2.6.0 不含 `cli` backend，要從 main 建 JAR。

<a id="build-the-prerequisites"></a>
## 建置前置工具

Floci JAR（從 main 建）：

```bash
git clone https://github.com/floci-io/floci.git && cd floci
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
```

會產出 `target/quarkus-app/quarkus-run.jar`，把 `FLOCI_JAR` 指到它。

agent-cli-adapters v0.2.2：

```bash
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.2.2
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
| `make tf-apply` | 先跑 `tf-init`，再建推論設定檔、IAM 角色與政策、log group |
| `make tf-check` | 用 `-detailed-exitcode` 跑第二次 plan，應該是 No changes |
| `make run` | 分別用設定檔 ARN 與 `PLAIN_MODEL` 呼叫模型 |
| `make tf-destroy` | 刪掉 Terraform 建的資源 |
| `make floci-down` | 只停掉這個 repo 啟動的 Floci |
| `make demo` | 依序跑 `floci-up`、`tf-apply`、`tf-check`、`run`、`tf-destroy`、`floci-down` |
| `make demo KEEP_RUNNING=1` | 跑 `floci-up`、`tf-apply`、`tf-check`、`run` 就停，Floci 和資源都留著，並印出接下來的步驟。用來示範 [demo-runbook.zh-TW.md](demo-runbook.zh-TW.md) 第 4 節的 AWS CLI 指令 |
| `make demo-finish` | 從那個穩定狀態接著跑 `tf-destroy`、`floci-down`。沒有這個 repo 啟動的 Floci 在跑、或 state 是空的時候，印出原因後失敗，不動任何東西 |
| `make aws-env` | 印出讓 AWS CLI 指向 Floci 的 `export`：`eval "$(make -s aws-env)"` |
| `make clean` | 刪掉 Terraform state、provider 快取與 lock 檔，以及 `.floci/` |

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
| `CLI_ARGS` | `claude,--model,sonnet`；`CLI=codex` 時是 `codex,--model,gpt-6-sol` | `make floci-up` | 以 `FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_ARGS` 傳給 Floci；不要拿掉 `--model`（見[已知限制](#known-limitations)） |
| `KEEP_RUNNING` | 未設定 | `make demo` | 設成 `1` 時跑完 `run` 就停，Floci 和資源都留著；用 `make demo-finish` 收尾 |
| `PLAIN_MODEL` | `us.anthropic.claude-sonnet-5-5`；`CLI=codex` 時是 `openai.gpt-6-sol` | `make run` | 設定檔 ARN 之後呼叫的一般模型 ID |
| `PYTHON` | `.venv/bin/python` | `make run` | 執行 `app/invoke.py` 的直譯器 |
| `FLOCI_ENDPOINT` | `http://localhost:4566` | `app/invoke.py` | `make run` 會依 `FLOCI_PORT` 設定；只有直接跑腳本時才需要自己設 |
| `AWS_REGION` | `us-east-1` | `app/invoke.py` | Terraform 用自己的 `region` 變數，預設也是 `us-east-1` |

`make floci-up` 另外會設 `FLOCI_SERVICES_BEDROCK_RUNTIME_BACKEND=cli` 與 `FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_COMMAND`（`ADAPTER_BIN` 的絕對路徑），並在 `.floci/` 裡啟動 Floci，讓它寫出的資料不會弄髒 repo。

Terraform 變數在 `terraform/variables.tf`：`floci_endpoint`、`region`、`name_prefix`（預設 `local-bedrock`）、`source_inference_profile_id`（預設 `us.anthropic.claude-sonnet-4-6`）。

<a id="terraform-state"></a>
## Terraform state

- 用 local backend：`terraform/terraform.tfstate`，加上 `terraform/.terraform/` 與 `terraform/.terraform.lock.hcl`，全部都在 .gitignore 裡。
- Floci 預設把資源放在記憶體，停掉就沒了。先跑 `make tf-destroy` 再跑 `make floci-down`，不然 state 會指向已經不存在的資源。
- `make clean` 會全部重設：state 檔、provider 快取、lock 檔與 `.floci/`。下次 `make tf-apply` 會重新下載 provider。

<a id="known-limitations"></a>
## 已知限制

這些要等 Floci 修正。

1. **用推論設定檔 ARN 時，Floci 必須帶 `claude,--model,sonnet` 啟動。** Floci 把設定檔 ARN 原樣交給 adapter，adapter v0.2.2 認不出它是 Claude 模型，會回 `ValidationException: Model ID arn:...:application-inference-profile/... is not a Claude model`。`scripts/start-floci.sh` 預設就帶 `--model sonnet`，所以所有請求都用 Claude Code 的 sonnet，不管 modelId 是什麼。`CLI=codex` 時預設帶 `codex,--model,gpt-6-sol`，原因相同。追蹤於 Floci [#11053](https://github.com/floci-io/floci/issues/11053)，adapter 也要配合修改。
2. **推論設定檔先從 Sonnet 4.6 複製。** Floci 的模型目錄還沒有 `us.anthropic.claude-sonnet-5-5`，`data aws_bedrock_inference_profile` 讀它會回 `couldn't find resource`。目錄補上之後，把 `terraform/variables.tf` 的 `source_inference_profile_id` 改成 `us.anthropic.claude-sonnet-5-5` 即可。直接用一般模型 ID 呼叫 `us.anthropic.claude-sonnet-5-5` 今天就能用。
3. **不能開 invocation logging。** `aws_bedrock_model_invocation_logging_configuration` 在 Floci 回 `UnknownOperationException: Unknown operation: PUT /logging/modelinvocations`，所以這個 repo 只建 log group。追蹤於 Floci [#11054](https://github.com/floci-io/floci/issues/11054)。現在加下面這段 apply 會失敗；Floci 支援之後就可以加，`aws_iam_role.logging` 要另外建一個讓 `bedrock.amazonaws.com` assume 的角色：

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

4. **帶 tools 或 guardrailConfig 的請求會被 adapter 拒絕**，Claude Code 和 Codex 都一樣。 這部分本機只驗「通不通」，內容過濾與工具迴圈還是在 SIT 用真的 Bedrock 驗。
5. **回答品質跟正式環境的模型不同。** 回答的是 Claude Code，不是 Bedrock 上的模型，品質評估在 SIT 做。

<a id="containers"></a>
## 容器

官方 Floci 映像檔裡沒有 adapter，也沒有 `claude`，選 `cli` backend 會在啟動時失敗。要用容器，得用 agent-cli-adapters repo 的 `docker/Dockerfile`，以有 `cli` backend 的 Floci 映像檔（例如 `floci/floci:nightly`）當 `FLOCI_IMAGE` 建一個新映像檔，並在容器裡登入 Claude Code（登入資料放在 `/app/cli-logins` volume）。埠只綁 loopback：`-p 127.0.0.1:4566:4566`。這條路徑沒有在這個 repo 實測，建議先用 JAR。

<a id="security"></a>
## 安全

- 連得到 Floci 埠的人都能用你的登入送請求。不要把 `QUARKUS_HTTP_HOST` 改成 `0.0.0.0`。
- 金鑰一律用 `test`／`test`，不要把真的 AWS 金鑰放進這個 repo。
- 用完執行 `make floci-down`。
- 訂閱的 5 小時與每週額度跟你平常用 Claude Code 共用。

<a id="license"></a>
## 授權

MIT，詳見 [LICENSE](LICENSE)。
