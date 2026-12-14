[English](README.md) | **繁體中文**

# local-bedrock-floci：本機開發 Bedrock，不用等 AWS 權限

用 Terraform 在本機 Floci 建好 Bedrock 應用程式推論設定檔與 IAM 角色，再用 boto3 呼叫 `InvokeModel` 與 `InvokeModelWithResponseStream`。回答由你自己登入的 Claude Code 產生，整條路徑不經過 AWS。

## 為什麼

本機開發要呼叫模型，今天有兩個卡點：

1. **新人要先等 AWS 角色。** 要有 Bedrock invoke 權限的角色、設好 aws-vault，agent 才跑得起來。
2. **每次本機測試都花真的 token。** 跑 eval、改 prompt 重試，都按 token 計費。

這個 repo 的做法：Floci 在本機模擬 Bedrock，Bedrock Runtime 用 `cli` backend 把請求轉給 agent-cli-adapters，再由 Claude Code 回答。程式只改 `endpoint_url`，Terraform 只改 provider 的 `endpoints`。

## 架構

```text
app/invoke.py (boto3)            terraform/ (hashicorp/aws ~> 6.0)
  endpoint_url=localhost:4566      endpoints { bedrock, iam, sts, logs }
          │                                   │
          ▼                                   ▼
        Floci  ── bedrock-runtime (backend=cli) ── bedrock 控制面（推論設定檔、模型目錄）
          │
          ▼  stdin：Converse JSON，stdout：ConverseStream JSONL
  agent-cli-adapters v0.2.2 ──► claude（用你自己的訂閱登入）
```

金鑰填 `test`／`test`，Floci 不檢查。Floci 預設只聽 `127.0.0.1`。

## 需要的東西

| 項目 | 版本或說明 |
|---|---|
| JDK | 25 |
| Go | 用來建 adapter |
| Terraform | 1.6 以上（實測 1.15.8，provider hashicorp/aws 6.75.0） |
| Python | 3.9 以上，`make venv` 會裝 boto3 |
| Claude Code | `claude` 在 `PATH` 上，而且已經登入 |

Floci 最新正式版 2.6.0 不含 `cli` backend，要從 main 建 JAR。

## 步驟

現場示範的完整流程與排錯見 [demo-runbook.zh-TW.md](demo-runbook.zh-TW.md)。

### 1. 建 Floci（從 main）

```bash
git clone https://github.com/floci-io/floci.git && cd floci
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package   # 產出 target/quarkus-app/quarkus-run.jar
```

### 2. 建 agent-cli-adapters

```bash
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.2.2
go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

### 3. 一次跑完整個流程

```bash
export FLOCI_JAR=/path/to/floci/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=$HOME/bin/agent-cli-adapters
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home

make venv
make doctor        # 檢查工具、版本、FLOCI_JAR、ADAPTER_BIN 與埠
make demo          # floci-up → tf-apply → tf-check → run → tf-destroy → floci-down
```

`make demo` 會呼叫模型 4 次（推論設定檔 ARN 與一般模型 ID，各跑 InvokeModel 與串流一次），用的是你的 Claude Code 額度。4566 被占用時加 `FLOCI_PORT=4599`。

想分開跑：

```bash
make floci-up      # 背景啟動 Floci，log 在 .floci/floci.log
make tf-apply      # 建推論設定檔、IAM 角色與政策、log group
make tf-check      # 第二次 plan，應該是 No changes
make run           # 呼叫模型
make tf-destroy
make floci-down    # 只停掉這個 repo 啟動的 Floci
```

### 預期輸出（實測）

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

## 這個 repo 示範什麼

| 檔案 | 內容 | 狀態 |
|---|---|---|
| `terraform/main.tf` | `aws_bedrock_inference_profile`、`data aws_bedrock_inference_profile` | 可用：apply、第二次 plan 無差異、destroy |
| `terraform/main.tf` | `aws_iam_role`、`aws_iam_policy`（含 `bedrock:InferenceProfileArn` 條件）、attachment | 可用；Floci 預設不拿它檢查權限 |
| `terraform/main.tf` | `aws_cloudwatch_log_group` | 可用 |
| `app/invoke.py` | boto3 `invoke_model`、`invoke_model_with_response_stream`，Anthropic Messages body | 可用 |

boto3 設定重點：

```python
boto3.client("bedrock-runtime", endpoint_url="http://localhost:4566", region_name="us-east-1",
             aws_access_key_id="test", aws_secret_access_key="test",
             config=Config(read_timeout=330, retries={"total_max_attempts": 1}))
```

- `read_timeout` 要大於 Floci 的 `CLI_REQUEST_TIMEOUT_SECONDS`（預設 300）。
- 用 `total_max_attempts=1` 關掉重試；`max_attempts=1` 還是會多試一次，重複耗用額度。

## 已知限制（要等 Floci 修正）

1. **用推論設定檔 ARN 時，Floci 必須帶 `claude,--model,sonnet` 啟動。** Floci 把設定檔 ARN 原樣交給 adapter，adapter v0.2.2 認不出它是 Claude 模型，會回 `ValidationException: Model ID arn:...:application-inference-profile/... is not a Claude model`。`scripts/start-floci.sh` 預設就帶 `--model sonnet`，所以所有請求都用 Claude Code 的 sonnet，不管 modelId 是什麼。
2. **推論設定檔先從 Sonnet 4.6 複製。** Floci 的模型目錄還沒有 `us.anthropic.claude-sonnet-5-5`，`data aws_bedrock_inference_profile` 讀它會回 `couldn't find resource`。目錄補上之後，把 `variables.tf` 的 `source_inference_profile_id` 改成 `us.anthropic.claude-sonnet-5-5` 即可。直接用一般模型 ID 呼叫 `us.anthropic.claude-sonnet-5-5` 今天就能用。
3. **不能開 invocation logging。** `aws_bedrock_model_invocation_logging_configuration` 在 Floci 回 `UnknownOperationException: Unknown operation: PUT /logging/modelinvocations`，所以這個 repo 只建 log group。Floci 支援之後可以加：

   ```hcl
   # 目前 Floci 不支援，加了 apply 會失敗
   resource "aws_bedrock_model_invocation_logging_configuration" "this" {
     logging_config {
       text_data_delivery_enabled = true
       cloudwatch_config {
         log_group_name = aws_cloudwatch_log_group.invocations.name
         role_arn       = aws_iam_role.logging.arn # 另外建一個讓 bedrock.amazonaws.com assume 的角色
       }
     }
   }
   ```

4. **帶 tools 或 guardrailConfig 的請求會被 adapter 拒絕。** 這部分本機只驗「通不通」，內容過濾與工具迴圈還是在 SIT 用真的 Bedrock 驗。

## 用容器跑可以嗎

官方 Floci 映像檔裡沒有 adapter，也沒有 `claude`，選 `cli` backend 會在啟動時失敗。要用容器，得用 agent-cli-adapters repo 的 `docker/Dockerfile`，以有 `cli` backend 的 Floci 映像檔（例如 `floci/floci:nightly`）當 `FLOCI_IMAGE` 建一個新映像檔，並在容器裡登入 Claude Code（登入資料放在 `/app/cli-logins` volume）。埠只綁 loopback：`-p 127.0.0.1:4566:4566`。這條路徑沒有在這個 repo 實測，建議先用 JAR。

## 安全

- 連得到 Floci 埠的人都能用你的登入送請求。不要把 `QUARKUS_HTTP_HOST` 改成 `0.0.0.0`。
- 用完執行 `make floci-down`。
- 訂閱的 5 小時與每週額度跟你平常用 Claude Code 共用。
