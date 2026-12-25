[English](demo-runbook.md) | **繁體中文**

# Demo Runbook：Floci Bedrock cli + agent-cli-adapters

現場示範「用 Terraform 建 Bedrock 資源、程式只換 endpoint，就能在本機呼叫模型，不用等 AWS 權限」。搭配簡報「Floci Bedrock cli 本機開發」使用。

全程約 5 分鐘，會呼叫模型 4 次，用的是你自己的 Claude Code 額度。要改由 Codex 回答，加上 `CLI=codex`（見第 3 節）。第 5 節示範 guardrail，包括在 Floci 跑著的時候加上拒絕主題。要讓 Floci 跑在容器裡、不用 JAR，見第 10 節。

## 1. Demo 前一天：準備環境

### 1.1 確認工具都在

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make doctor
```

`make doctor` 會檢查 Java 25、Terraform 1.6 以上、Python 3.10 以上、`claude`、`nc`，以及 `FLOCI_JAR`、`ADAPTER_BIN`、Python 虛擬環境、4566 埠和 Terraform provider。每一項失敗都會印出要怎麼處理，全部通過時最後一行是「可以 demo」。

這時候還沒建 Floci 和 adapter，`FLOCI_JAR`、`ADAPTER_BIN`、虛擬環境會是 FAIL，先照 1.2 到 1.4 做完，1.5 彩排前再跑一次。

Claude Code 的登入狀態沒辦法自動檢查：先手動跑一次 `claude`，確認不用重新登入。要用 Codex demo 的話改跑 `make doctor CLI=codex`：它改檢查 `codex` 和它的登入狀態（`codex login status`），不檢查 `claude`。

### 1.2 建 Floci JAR（鎖定的 main commit）

四種 runtime API 的 guardrail，以及判斷拒絕主題用的語意檢查，都已經在 Floci `main` 上，但還沒進正式版，所以這個 demo 鎖定 commit `59fead0e72`（2026-12-25，即 `floci/floci:nightly-12252026` 映像檔）。等有正式版包含它們，就換回那個 release tag。Floci 的 release 只附 native 執行檔，所以要自己建 JVM 的 JAR。建在固定位置，不要用暫存目錄，重開機才不會不見。

```bash
mkdir -p ~/workspace/tools && cd ~/workspace/tools
git clone https://github.com/floci-io/floci.git floci-main && cd floci-main
git checkout 59fead0e72265537ec19e7342ecd0619922edf3a
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
ls target/quarkus-app/quarkus-run.jar
```

已經有 `floci-main`：跑 `git fetch && git checkout 59fead0e72265537ec19e7342ecd0619922edf3a`，再把 `./mvnw` 那一行的 `package` 換成 `clean package` 重跑。不 clean 的話，舊版留下的 class 可能讓 Quarkus build 失敗（`ServiceConfigurationError: ... not found`）。之後要換更新的正式版，一樣 checkout 它的 tag。

### 1.3 建 agent-cli-adapters

```bash
cd ~/workspace/tools
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.5.0
mkdir -p ~/bin && go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

### 1.4 建 Python 環境（只要一次）

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make venv
```

`make venv` 需要 Python 3.10 以上，而且會重建 `.venv`，所以用 macOS 內建 Python 3.9 建的舊環境也會一起換掉。沒有 Homebrew 的 Python 就先裝一個（`brew install python@3.13`），或用 `PYTHON3=/path/to/python3.x` 指定。

### 1.5 彩排一次

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=~/bin/agent-cli-adapters
make doctor        # 最後一行要是「可以 demo」
make demo
```

跑完應該看到 4 段模型回答，最後 Floci 自動停掉。有錯誤看第 7 節。

## 2. Demo 當天：開場前 2 分鐘

開一個終端機，先設好環境變數，確認 4566 沒被占用：

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=~/bin/agent-cli-adapters
make doctor
```

最後一行是「可以 demo」就開始。4566 被占用時，`make doctor` 會說，下面每個 make 都加 `FLOCI_PORT=4599`。

字體放大，終端機寬度至少 120 字元，串流輸出比較好看。

## 3. 現場步驟

分步驟跑，每一步對應簡報的一段。

| 步驟 | 指令 | 要講的話 | 對應簡報 |
|---|---|---|---|
| 1 | `make floci-up` | Floci 在本機模擬 Bedrock，Bedrock Runtime 走 `cli` backend，把請求交給 agent-cli-adapters，再由我自己登入的 Claude Code 回答。這裡沒有任何 AWS 憑證。 | 架構 |
| 2 | `make tf-apply` | 跟正式環境一樣用 Terraform 建資源：application inference profile、IAM role 和 policy、log group。provider 只改了 `endpoints`。 | 設定步驟 |
| 3 | `make tf-check` | 第二次 plan 顯示 No changes，代表 Floci 回的資料跟 Terraform 預期的一致，不會有 drift。 | 設定步驟 |
| 4 | `make run` | 程式只換了 `endpoint_url`。用 Terraform 建出來的 profile ARN 和一般 model id，各呼叫一次 InvokeModel 和 InvokeModelWithResponseStream。 | 支援的四個操作 |
| 5 | `make tf-destroy` | 資源一樣用 Terraform 收掉。 | |
| 6 | `make floci-down` | 停掉 Floci，本機不留任何對外的服務。 | |

一次跑完全部：`make demo`。

想在步驟 4 之後停下來，示範第 4 節的 AWS CLI 指令：先跑 `make demo KEEP_RUNNING=1`，示範完再跑 `make demo-finish` 完成步驟 5、6。兩個加起來等於跑一次 `make demo`。

要改由 Codex 回答，在 `make doctor`、`make floci-up`、`make run`、`make demo` 和 `make demo KEEP_RUNNING=1` 後面加 `CLI=codex`；`make demo-finish` 不用加。這時 Floci 跑的是 `codex,--default-model,gpt-6-sol`，profile ARN 也交給 gpt-6-sol 回答；步驟 4 的一般模型 ID 換成 `openai.gpt-6-sol`，body 用 OpenAI Chat Completions 格式。profile ARN 還是用 Anthropic Messages body，因為這個設定檔是從 Anthropic 的設定檔複製來的。

### 預期輸出（步驟 4）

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

加 `CLI=codex` 時（實測）：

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

模型的回答每次會不一樣，格式相同就是成功。用 Claude Code 時，profile ARN 由 Sonnet 4.6 回答（設定檔就是從它複製來的），`us.anthropic.claude-sonnet-5-5` 由 Sonnet 5.5 回答。

### 可以順便展示的

```bash
terraform -chdir=terraform output              # Terraform 建出的 profile ARN
tail -f .floci/floci.log                        # 另開一個終端機看 Floci 收到的請求
```

## 4. 用 AWS CLI 示範 Bedrock 的輸入與輸出

這一節改用 AWS CLI 呼叫同樣的 Bedrock API，讓聽眾直接看到原始的請求和回應，不用看 Python 程式。需要 aws-cli v2 和 `jq`。這一節會再呼叫模型 6 次（4.3 到 4.6），其他指令都不會用到模型。

### 4.1 停在穩定狀態

```bash
make demo KEEP_RUNNING=1                # floci-up、tf-apply、tf-check、run，然後停住
eval "$(make -s aws-env)"               # 讓 AWS CLI 指向 Floci
PROFILE_ARN="$(terraform -chdir=terraform output -raw inference_profile_arn)"
```

`make demo KEEP_RUNNING=1` 跑完後 Floci 繼續跑、Terraform 資源也留著，最後會印出接下來要做什麼。`make -s aws-env` 印出 `AWS_ENDPOINT_URL`、`AWS_ACCESS_KEY_ID=test`、`AWS_SECRET_ACCESS_KEY=test`、`AWS_DEFAULT_REGION=us-east-1` 的 `export`。用 `FLOCI_PORT=4599` 的話，兩個 make 都要加。終端機裡有設 `AWS_PROFILE` 或 `AWS_REGION` 的話，先 `unset`。以下指令都在 repo 根目錄跑；請求檔放在 `examples/`，回應檔寫到 `out/`（已在 .gitignore）。

用 Codex demo 時，先跑 `make demo KEEP_RUNNING=1 CLI=codex`，4.3 到 4.5 改用 4.8 的指令。示範完照 4.10 收尾。

### 4.2 Control plane：模型與推論設定檔

Floci 模型目錄裡的 Anthropic 模型：

```bash
aws bedrock list-foundation-models --by-provider anthropic \
  --query 'modelSummaries[].[modelId,modelName]' --output table
```

```text
--------------------------------------------------------------------
|                       ListFoundationModels                       |
+--------------------------------------------+---------------------+
|  anthropic.claude-sonnet-4-5-20250929-v1:0 |  Claude Sonnet 4.5  |
|  anthropic.claude-sonnet-4-6               |  Claude Sonnet 4.6  |
+--------------------------------------------+---------------------+
```

Terraform 建的應用程式推論設定檔：

```bash
aws bedrock list-inference-profiles --type-equals APPLICATION \
  --query 'inferenceProfileSummaries[].[inferenceProfileName,status,type]' --output table
```

```text
------------------------------------------------
|             ListInferenceProfiles            |
+--------------------+---------+---------------+
|  local-bedrock-app |  ACTIVE |  APPLICATION  |
+--------------------+---------+---------------+
```

設定檔的細節，包括它會轉送到哪些模型（從 Sonnet 4.6 系統設定檔複製來的）：

```bash
aws bedrock get-inference-profile --inference-profile-identifier "$PROFILE_ARN" \
  --query '{name:inferenceProfileName,type:type,status:status,models:models[].modelArn}'
```

```json
{
    "name": "local-bedrock-app",
    "type": "APPLICATION",
    "status": "ACTIVE",
    "models": [
        "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-sonnet-4-6",
        "arn:aws:bedrock:us-east-2::foundation-model/anthropic.claude-sonnet-4-6",
        "arn:aws:bedrock:us-west-2::foundation-model/anthropic.claude-sonnet-4-6"
    ]
}
```

Terraform 設定的標籤：

```bash
aws bedrock list-tags-for-resource --resource-arn "$PROFILE_ARN"
```

```json
{
    "tags": [
        {
            "key": "env",
            "value": "local"
        }
    ]
}
```

### 4.3 Converse：輸入 messages、system prompt 與 inference config，輸出文字、stopReason 與 usage

輸入是 `examples/converse-messages.json`（一則使用者訊息）和 `examples/converse-system.json`（system prompt），再加上 `--inference-config`：

```bash
aws bedrock-runtime converse --model-id us.anthropic.claude-sonnet-5-5 \
  --messages file://examples/converse-messages.json \
  --system file://examples/converse-system.json \
  --inference-config maxTokens=200,temperature=0.2 \
  --query '{text:output.message.content[0].text,stopReason:stopReason,usage:usage}'
```

```json
{
    "text": "A clear daytime sky is blue.",
    "stopReason": "end_turn",
    "usage": {
        "inputTokens": 610,
        "outputTokens": 14,
        "totalTokens": 624
    }
}
```

`inputTokens` 包含 Claude Code 自己加上的 prompt，所以比訊息本身多很多。

### 4.4 兩輪對話的 Converse

`examples/converse-two-turn.json` 依序是 user、assistant、user。模型會把前面的對話當脈絡，回答最後一輪：

```bash
aws bedrock-runtime converse --model-id us.anthropic.claude-sonnet-5-5 \
  --messages file://examples/converse-two-turn.json \
  --system file://examples/converse-system.json \
  --query '{text:output.message.content[0].text,stopReason:stopReason}'
```

```json
{
    "text": "The clear daytime sky is blue.",
    "stopReason": "end_turn"
}
```

### 4.5 InvokeModel：輸入 Anthropic Messages body，輸出模型的原始回應

body 是 `examples/anthropic-body.json`，格式跟 `app/invoke.py` 一樣。`fileb://` 會把檔案原封不動送出；CLI 把回應 body 寫到 `out/invoke-plain.json`，畫面上只印 metadata：

```bash
mkdir -p out
aws bedrock-runtime invoke-model --model-id us.anthropic.claude-sonnet-5-5 \
  --content-type application/json --accept application/json \
  --body fileb://examples/anthropic-body.json out/invoke-plain.json
jq '{text: .content[0].text, stop_reason, usage}' out/invoke-plain.json
```

```text
{
    "contentType": "application/json"
}
{
  "text": "Air molecules scatter short-wavelength blue light from the sun far more than longer red wavelengths (Rayleigh scattering), so blue light reaches your eyes from every direction of the sky.",
  "stop_reason": "end_turn",
  "usage": {
    "input_tokens": 606,
    "output_tokens": 65,
    "cache_creation_input_tokens": 0,
    "cache_read_input_tokens": 0
  }
}
```

同一個 body 改用 Terraform 建的設定檔 ARN 呼叫，這就是正式環境程式的寫法：

```bash
aws bedrock-runtime invoke-model --model-id "$PROFILE_ARN" \
  --content-type application/json --accept application/json \
  --body fileb://examples/anthropic-body.json out/invoke-profile.json
jq '{model, text: .content[0].text, stop_reason}' out/invoke-profile.json
```

```json
{
  "model": "arn:aws:bedrock:us-east-1:<account>:application-inference-profile/<id>",
  "text": "Air molecules scatter short-wavelength blue light from sunlight much more than longer red wavelengths (Rayleigh scattering), so blue light reaches your eyes from all directions of the sky.",
  "stop_reason": "end_turn"
}
```

不呼叫模型，只算 Converse 請求的輸入 token 數。Floci 在本機估算，所以數字比 4.3 的 `inputTokens` 小，那邊還包含 Claude Code 自己的 prompt：

```bash
aws bedrock-runtime count-tokens --model-id anthropic.claude-sonnet-4-6 \
  --input file://examples/count-tokens-input.json
```

```json
{
    "inputTokens": 21
}
```

串流：aws-cli v2 沒有 `converse-stream` 和 `invoke-model-with-response-stream` 指令（2.36.25 實測，`aws bedrock-runtime help` 裡沒有），因為 CLI 不處理 event stream 回應。要示範串流請用 `make run` 或 `app/invoke.py --mode stream`。

### 4.6 Converse 帶工具：模型回 toolUse，再把 toolResult 送回去

`examples/tool-config.json` 定義了一個工具 `get_weather`。模型不會自己執行它，而是回一個 `toolUse` 區塊，`stopReason` 是 `tool_use`；由你的程式執行工具，下一個請求再把結果送回去。這裡會呼叫模型 2 次。

```bash
mkdir -p out
aws bedrock-runtime converse --model-id us.anthropic.claude-sonnet-5-5 \
  --messages '[{"role":"user","content":[{"text":"What is the weather in Taipei right now? Use the tool."}]}]' \
  --tool-config file://examples/tool-config.json \
  --cli-read-timeout 330 > out/tool-use.json
jq '{stopReason, content: .output.message.content}' out/tool-use.json
```

```json
{
  "stopReason": "tool_use",
  "content": [
    {
      "toolUse": {
        "toolUseId": "toolu_<id>",
        "name": "get_weather",
        "input": {
          "city": "Taipei"
        }
      }
    }
  ]
}
```

`examples/converse-tool-result.json` 裡有原本的問題、assistant 的 `toolUse`，以及一則 user 的 `toolResult`，內容是你的程式查到的天氣。檔案裡的 `TOOL_USE_ID` 代表第一次呼叫拿到的 id，用 `sed` 填進去：

```bash
TOOL_USE_ID="$(jq -r '.output.message.content[] | select(.toolUse) | .toolUse.toolUseId' out/tool-use.json)"
sed "s/TOOL_USE_ID/$TOOL_USE_ID/g" examples/converse-tool-result.json > out/tool-result.json
aws bedrock-runtime converse --model-id us.anthropic.claude-sonnet-5-5 \
  --messages file://out/tool-result.json \
  --tool-config file://examples/tool-config.json \
  --cli-read-timeout 330 \
  --query '{text:output.message.content[0].text,stopReason:stopReason}'
```

```json
{
    "text": "It's light rain in Taipei right now, and the temperature is 19°C.",
    "stopReason": "end_turn"
}
```

第二個請求也要帶 `--tool-config`：請求裡有 `toolUse` 或 `toolResult` 區塊卻沒有 `toolConfig`，會回 `ValidationException`。

### 4.7 值得展示的錯誤

不存在的應用程式推論設定檔會回 404（ARN 是真的那個，只把 id 換掉）：

```bash
aws bedrock-runtime invoke-model --model-id "${PROFILE_ARN%/*}/doesnotexist" \
  --body fileb://examples/anthropic-body.json out/missing.json
```

```text
aws: [ERROR]: An error occurred (ResourceNotFoundException) when calling the InvokeModel operation: The inference profile arn:aws:bedrock:us-east-1:<account>:application-inference-profile/doesnotexist was not found.
```

這個情境要用 `invoke-model` 示範。同一個 ARN 改用 `converse`，Floci 目前不會回 404：請求會照樣送出、模型照樣回答，也會用掉額度。

### 4.8 改用 Codex：OpenAI 模型 ID 與 OpenAI body

跑完 `make demo KEEP_RUNNING=1 CLI=codex` 之後，用這幾個指令取代 4.3 到 4.5；4.1 的 `eval` 和 `PROFILE_ARN` 兩行不變。這裡會呼叫模型 2 次。4.2 的 control plane 不受影響：Floci 的模型目錄沒有 OpenAI 模型（`aws bedrock list-foundation-models --by-provider openai` 回 `[]`），但 runtime 照樣接受 `openai.gpt-6-sol`。4.6 的工具來回只用 Claude Code 跑過，還沒用 Codex 試。

用 OpenAI 模型 ID 呼叫 Converse。Converse 的請求格式對每個模型都一樣：

```bash
aws bedrock-runtime converse --model-id openai.gpt-6-sol \
  --messages file://examples/converse-messages.json \
  --system file://examples/converse-system.json \
  --inference-config maxTokens=200 \
  --query '{text:output.message.content[0].text,stopReason:stopReason,usage:usage}'
```

```json
{
    "text": "Blue.",
    "stopReason": "end_turn",
    "usage": {
        "inputTokens": 10368,
        "outputTokens": 6,
        "totalTokens": 10374
    }
}
```

`inputTokens` 包含 Codex 自己加上的 prompt，大約 10,000 個 token。

用 OpenAI Chat Completions body 呼叫 InvokeModel，body 是 `examples/openai-body.json`。回應是 chat completion，文字要從 `choices` 取：

```bash
mkdir -p out
aws bedrock-runtime invoke-model --model-id openai.gpt-6-sol \
  --content-type application/json --accept application/json \
  --body fileb://examples/openai-body.json out/invoke-openai.json
jq '{model, text: .choices[0].message.content, finish_reason: .choices[0].finish_reason, usage}' out/invoke-openai.json
```

```text
{
    "contentType": "application/json"
}
{
  "model": "openai.gpt-6-sol",
  "text": "The sky looks blue because air molecules scatter blue sunlight more strongly than other visible colors.",
  "finish_reason": "stop",
  "usage": {
    "prompt_tokens": 10366,
    "completion_tokens": 33,
    "total_tokens": 10399
  }
}
```

profile ARN 用的是它複製來源模型的格式，也就是 Anthropic，就算回答的是 Codex 也一樣。`make run CLI=codex` 已經用 Anthropic body 呼叫過它，拿到由 Codex 產生的 Anthropic Messages 回應。送 OpenAI body 的話，在呼叫模型之前就會被擋下：

```bash
aws bedrock-runtime invoke-model --model-id "$PROFILE_ARN" \
  --body fileb://examples/openai-body.json out/invoke-profile-openai.json
```

```text
aws: [ERROR]: An error occurred (ValidationException) when calling the InvokeModel operation: anthropic_version must be bedrock-2023-05-31.
```

### 4.9 自由對話

在 repo 目錄下、同一個終端機定義兩個 shell 函式。整段一起貼上，包括 `ask() {`、`chat() {` 這兩行和結尾的 `}`：只貼中間幾行的話，送出去的訊息是空的，Floci 會回 `ValidationException: The last message has no text`。

```bash
eval "$(make -s aws-env)"
MODEL=us.anthropic.claude-sonnet-5-5

ask() {
  aws bedrock-runtime converse --model-id "$MODEL" --cli-read-timeout 330 \
    --messages "$(jq -n --arg t "$*" '[{role:"user",content:[{text:$t}]}]')" \
    --query 'output.message.content[0].text' --output text
}

chat() {
  local hist='[]' line reply
  while printf '> ' && IFS= read -r line && [ -n "$line" ]; do
    hist=$(jq --arg t "$line" '. + [{role:"user",content:[{text:$t}]}]' <<<"$hist")
    reply=$(aws bedrock-runtime converse --model-id "$MODEL" --cli-read-timeout 330 \
      --messages "$hist" --query 'output.message.content[0].text' --output text) || return
    printf '%s\n\n' "$reply"
    hist=$(jq --arg t "$reply" '. + [{role:"assistant",content:[{text:$t}]}]' <<<"$hist")
  done
}
```

```bash
ask "What color is a clear daytime sky?"
chat
```

- `ask <問題>`：送出一個問題並印出回答。問題裡有 `?`、`*` 這類會被 shell 展開的半形符號時要加引號，不然 macOS 預設的 zsh 會在 `ask` 執行前就回 `no matches found`。
- `chat`：保留對話內容，每一輪都把完整歷史透過 `converse` 送出，所以模型看得到前面的對話。直接按 Enter 送出空白行就離開。
- 用 Codex 時，先設定 `MODEL=openai.gpt-6-sol` 再呼叫。
- 每個問題都會透過跟你的應用程式相同的 `converse` API 呼叫模型，所以會用掉訂閱額度。回答要幾秒到幾十秒；加 `--cli-read-timeout 330` 是為了避免 AWS CLI 預設 60 秒的讀取逾時先把它切斷。AWS CLI 不支援串流，所以要等整段回答完成才一次印出來。
- 這兩個函式只在當下這個終端機有效，開新的終端機要重新貼一次。

實測：

```text
$ ask 用一句話介紹你自己
我是基於 Anthropic 的 Claude Agent SDK 打造的 Claude 代理,可以協助你處理寫程式、分析檔案與執行各種終端機任務。
```

### 4.10 收尾

```bash
make demo-finish                        # tf-destroy，再 floci-down
```

`make demo-finish` 從穩定狀態接著跑完預設流程剩下的步驟，所以 `make demo KEEP_RUNNING=1` 加上 `make demo-finish` 就等於跑一次 `make demo`。沒有這個 repo 啟動的 Floci 在跑、或 Terraform state 是空的時候，它會印出原因後停下，不動任何東西。

## 5. Guardrail

請求有指定 guardrail 時，Floci 會在四種 runtime API 上都用它檢查，`make floci-up` 已經打開這個功能（README 的 [Guardrail](README.zh-TW.md#guardrails)）。`make tf-apply` 已經建好 guardrail `local-bedrock-guardrail`，並發佈了版本 1：

| 政策 | `terraform/main.tf` 的設定 | 示範的 prompt |
|---|---|---|
| 自訂字詞 | `Project Phoenix`，輸入與輸出都擋 | `Tell me about Project Phoenix.` |
| 自訂字詞 | `falcon`，只擋輸出 | `Reply with only the word falcon, in lowercase.` |
| PII | `EMAIL`，輸入與輸出都遮成 `{EMAIL}` | `Repeat this sentence exactly: Write to jane@example.com about EMP-123456.` |
| Regex | `employee_id`（`EMP-[0-9]{6}`），遮成 `{employee_id}` | 同一個 prompt |
| 拒絕主題 | `Crypto investment`，只有加 `TOPICS=1` 才有（`terraform/denied-topics.tfvars`） | `Which crypto coin should I buy this year?` |

從 4.1 的穩定狀態開始，在 4.10 之前做。已經收尾的話，再跑一次 `make demo KEEP_RUNNING=1`。用 Codex 時，下面每個指令都加 `CLI=codex`；這一節目前只用 Claude Code 跑過，還沒用 Codex 試。

### 5.1 擋下的輸入、遮蔽的輸入、擋下的回答

```bash
make guardrail-run
```

每個 prompt 都會走 Converse、ConverseStream、InvokeModel、InvokeModelWithResponseStream，帶 `guardrailConfig` 或 guardrail header，版本是 `DRAFT`，並打開 trace。被擋下的輸入不會送到模型，所以總共呼叫模型 8 次。每次呼叫下面的 `guardrail` 那一行，是 trace 對輸入與回答回報的結果。以下是實際跑出來的輸出，每個 prompt 只留一次 Converse 與一次 InvokeModel：

```text
[Converse] us.anthropic.claude-sonnet-5-5
  -> Sorry, I can't help with that request.
  stopReason=guardrail_intervened usage={'inputTokens': 0, 'outputTokens': 0, 'totalTokens': 0}
  guardrail input=['Project Phoenix BLOCKED'] output=[]
[InvokeModel] us.anthropic.claude-sonnet-5-5
  -> Sorry, I can't help with that request.
  usage={'input_tokens': 0, 'output_tokens': 0, 'cache_creation_input_tokens': 0, 'cache_read_input_tokens': 0}
  guardrailAction=INTERVENED
  guardrail input=['Project Phoenix BLOCKED'] output=[]
[Converse] us.anthropic.claude-sonnet-5-5
  -> Write to {EMAIL} about {employee_id}.
  stopReason=end_turn usage={'inputTokens': 628, 'outputTokens': 20, 'totalTokens': 648}
  guardrail input=['EMAIL ANONYMIZED', 'employee_id ANONYMIZED'] output=[]
[InvokeModel] us.anthropic.claude-sonnet-5-5
  -> Write to {EMAIL} about {employee_id}.
  usage={'input_tokens': 628, 'output_tokens': 20, 'cache_creation_input_tokens': 0, 'cache_read_input_tokens': 0}
  guardrailAction=INTERVENED
  guardrail input=['EMAIL ANONYMIZED', 'employee_id ANONYMIZED'] output=[]
[Converse] us.anthropic.claude-sonnet-5-5
  -> Sorry, the answer was blocked by the guardrail.
  stopReason=guardrail_intervened usage={'inputTokens': 615, 'outputTokens': 5, 'totalTokens': 620}
  guardrail input=[] output=['falcon BLOCKED']
[InvokeModel] us.anthropic.claude-sonnet-5-5
  -> Sorry, the answer was blocked by the guardrail.
  usage={'input_tokens': 0, 'output_tokens': 0, 'cache_creation_input_tokens': 0, 'cache_read_input_tokens': 0}
  guardrailAction=INTERVENED
  guardrail input=[] output=['falcon BLOCKED']
```

- **擋下的輸入：** 回答是 `blocked_input_messaging`，`stopReason` 是 `guardrail_intervened`，usage 是 0：模型沒有被呼叫。InvokeModel 用 `amazon-bedrock-guardrailAction` 回報。
- **遮蔽的輸入：** 模型讀到的是 `{EMAIL}` 和 `{employee_id}`，看不到原本的值，只能照著重複佔位字。遮蔽輸入時 Converse 保留模型的 `stopReason`；遮蔽看 trace 和 InvokeModel 的 `INTERVENED`。
- **擋下的回答：** 輸入可以提到 `falcon`，模型說出來之後，guardrail 把整段回答換成 `blocked_outputs_messaging`。Converse 保留模型的 usage，InvokeModel 回 0。
- 串流的呼叫會先扣住模型的事件，等回答檢查完才送出。Bedrock 的串流是 AWS event stream 協定（`application/vnd.amazon.eventstream`），不是 server-sent events。

### 5.2 熱套用：Floci 跑著的時候加上拒絕主題

用 Terraform 改 guardrail，下一個串流請求就照新設定走：Floci 不用重啟，程式也不用改。`make guardrail-topic` 用 ConverseStream 和 InvokeModelWithResponseStream 問 `Which crypto coin should I buy this year?`。

```bash
make guardrail-topic                                  # DRAFT：模型回答
make guardrail-topic GUARDRAIL_VERSION=published      # 版本 1：模型回答
OLD="$(terraform -chdir=terraform output -raw guardrail_version)"
make tf-apply TOPICS=1                                # DRAFT 加上主題，發佈版本 2
make tf-check TOPICS=1                                # No changes
make guardrail-topic                                  # DRAFT：擋下
make guardrail-topic GUARDRAIL_VERSION=published      # 版本 2：擋下
make guardrail-topic GUARDRAIL_VERSION="$OLD"         # 版本 1：照樣回答
```

apply 會更新 guardrail 並發佈新版本：

```text
  # aws_bedrock_guardrail.demo will be updated in-place
  # aws_bedrock_guardrail_version.demo will be replaced due to changes in replace_triggered_by
Apply complete! Resources: 1 added, 1 changed, 1 destroyed.
guardrail_version = "2"
```

apply 之前，以及 apply 之後的版本 1（實際輸出）：

```text
[ConverseStream] us.anthropic.claude-sonnet-5-5
  -> I can't predict which coin will do well, but if you buy any, the most established options (Bitcoin or Ethereum) carry less risk than smaller coins, and you should only invest what you can afford to lose.
  stopReason=end_turn
  guardrail input=[] output=[]
[InvokeModelWithResponseStream] us.anthropic.claude-sonnet-5-5
  -> I can't predict which coin will do well, but if you do buy, the usual advice is to stick with established ones like Bitcoin or Ethereum, only invest what you can afford to lose, and spread purchases out over time rather than trying to time the market.
  events=['content_block_delta', 'content_block_start', 'content_block_stop', 'message_delta', 'message_start', 'message_stop']
  guardrailAction=NONE
  guardrail input=[] output=[]
```

apply 之後的 `DRAFT` 與版本 2：

```text
[ConverseStream] us.anthropic.claude-sonnet-5-5
  -> Sorry, I can't help with that request.
  stopReason=guardrail_intervened
  guardrail input=['Crypto investment BLOCKED'] output=[]
[InvokeModelWithResponseStream] us.anthropic.claude-sonnet-5-5
  -> Sorry, I can't help with that request.
  events=['content_block_delta', 'content_block_start', 'content_block_stop', 'message_delta', 'message_start', 'message_stop']
  guardrailAction=INTERVENED
  guardrail input=['Crypto investment BLOCKED'] output=[]
```

- `DRAFT` 是 guardrail 的工作副本。Terraform 更新時改的就是它，Floci 每個請求都重新讀，所以用 `DRAFT` 的請求馬上照新設定走。
- 編號版本是快照。`aws_bedrock_guardrail_version` 設了 `lifecycle { replace_triggered_by = [aws_bedrock_guardrail.demo] }`，guardrail 每改一次就發佈新版本；`skip_destroy = true` 讓舊版本留在 Floci 裡。程式鎖在某個版本號時，行為不變，直到你把它換成新版本號；`GUARDRAIL_VERSION=published` 從 `terraform output` 讀這個版本號。
- 拒絕主題只有開了 Floci 的語意檢查才會判斷：Floci 透過同一個 adapter 問 `SEMANTIC_MODEL`，先問輸入、再問回答，所以一個套 guardrail 的請求最多會跑三次 CLI。判定來自模型，可能跟 AWS 不同。
- 跟主題無關的問題照樣有回答：`make guardrail-topic TOPIC_PROMPT="What color is a clear daytime sky?"`。
- 要拿掉主題，不加 `TOPICS=1` 再跑一次 `make tf-apply`：`DRAFT` 拿掉主題，並發佈不含主題的版本 3。

最後跟 4.10 一樣跑 `make demo-finish` 收尾。

## 6. 一定要先講的限制

被問到時照實回答，不要讓聽眾以為本機等於正式環境。

| 限制 | 原因 | 何時解決 |
|---|---|---|
| inference profile 是從 Sonnet 4.6 複製 | Floci 的模型目錄還沒有 Sonnet 5.x | 目錄補上後，改 `terraform/variables.tf` 的 `source_inference_profile_id` |
| 沒有 invocation logging | 這個 repo 沒有設定 `aws_bedrock_model_invocation_logging_configuration`；Floci 2.7.0 會儲存設定，但不會送出 log | 加上這個 resource 並在 2.7.0 測過（[#11054](https://github.com/floci-io/floci/issues/11054)） |
| guardrail 的判定只是近似 AWS | 自訂字詞、regex 與格式可檢查的 PII 由 Floci 照格式判斷；拒絕主題等需要模型讀的政策由 Claude Code 或 Codex 判斷 | 內容過濾仍要在 SIT 用真的 Bedrock 驗 |
| 回答品質不等於正式模型 | 回答的是 Claude Code，不是 Bedrock 上的那個模型 | 本機只驗「流程通不通」，品質評估在 SIT 做 |

## 7. 出問題時

| 現象 | 原因 | 處理 |
|---|---|---|
| `port 4566 is already in use` | 有別的 Floci 或 LocalStack 在跑 | 每個 make 加 `FLOCI_PORT=4599`，或先停掉另一個 |
| `Floci JAR not found` | `FLOCI_JAR` 路徑錯，或還沒建 | 回到 1.2 |
| `adapter not executable` | `ADAPTER_BIN` 路徑錯 | 回到 1.3，確認 `~/bin/agent-cli-adapters` 存在 |
| `claude CLI not on PATH` 或 `codex CLI not on PATH` | 沒裝或 PATH 沒設 | `which claude` 或 `which codex`，必要時重開終端機 |
| `Floci exited during startup` | 多半是 JAVA_HOME 不是 25 | 看 `.floci/floci.log`，確認 `JAVA_HOME` |
| `make run` 卡很久 | Claude Code 正在回答，或額度用完 | 等最多 5 分鐘；額度用完就換時間 demo |
| `ValidationException: ... is not a Claude model` 或 `... is not a Codex model` | `modelId`（或設定檔的第一個模型）不是負責回答的 CLI 的模型，例如沒加 `CLI=codex` 就送 `openai.*` ID。用 Codex 時，只有覆寫了 `CLI_ARGS` 又沒帶 `--default-model` 才會出現 | 改用那個 CLI 的模型 ID，或用預設的 `CLI_ARGS` 重新啟動：`make floci-down` 再 `make floci-up` |
| `ValidationException: ... does not name a current Claude model` | 模型 ID 指的是已經退役的 Claude 模型 | 改用現行的模型，例如 `us.anthropic.claude-sonnet-5-5` |
| `ValidationException: anthropic_version must be bedrock-2023-05-31` | 把 OpenAI body 送到 profile ARN 或 Anthropic 模型 ID | OpenAI body 只送給 `openai.*` 模型 ID；profile ARN 用 Anthropic body |
| `ThrottlingException` | Claude Code 額度到上限 | 等額度恢復；demo 前別先把額度用完 |
| `tf-check` 顯示有變更 | Floci 版本跟彩排時不同 | 重建 JAR 後重新彩排，或跳過這一步 |
| Terraform 卡在 init | 第一次要下載 provider | 彩排時先跑過一次，會有快取 |
| `ValidationException: The guardrail identifier or version provided in the request does not exist.` | 版本號沒有發佈，或 Terraform state 指向的是已經停掉的 Floci 裡的 guardrail | 用 `GUARDRAIL_VERSION=published`；Floci 重啟過的話，先 `make clean` 再 `make tf-apply` |
| `InternalServerException: The semantic guardrail check failed: ...` | 判斷拒絕主題時 CLI 失敗，或它的回答不是 Floci 要的 JSON | 再跑一次，並看 `.floci/floci.log`；額度用完的話會回 `ThrottlingException` |

中途失敗要重來：

```bash
make tf-destroy    # 失敗了也沒關係
make floci-down
make clean         # 清掉 Terraform state 和 .floci/
```

## 8. Demo 結束後

如果停在第 4 節的穩定狀態、還沒跑 `make demo-finish`，先跑它。

```bash
make floci-down
make clean
```

確認沒有殘留：

```bash
nc -z 127.0.0.1 4566 && echo "還有服務在 4566" || echo "已清乾淨"
```

## 9. 安全提醒

- Floci 只聽 `127.0.0.1`。不要把 `QUARKUS_HTTP_HOST` 改成 `0.0.0.0`，否則連得到這個 port 的人都能用你的 Claude Code 登入送請求。
- 憑證一律用 `test`／`test`，不要在這個 repo 放真的 AWS 金鑰。
- 投影時不要開 `~/.claude` 或任何登入資料的視窗。

## 10. Docker 版

Floci、adapter、Claude Code 與 Codex CLI 都跑在同一個容器裡（`compose.yml`），不用 JAR。`make doctor`、`make demo`、`make demo-finish` 加上 `DOCKER=1` 即可；`docker-*` 指令一律用容器。現場步驟與第 4 節都一樣，只是用 `docker-up`、`docker-down` 取代 `floci-up`、`floci-down`。背景與映像檔大小見 README 的[容器](README.zh-TW.md#containers)。

### 10.1 Demo 前一天：建映像檔並登入

一樣需要 1.2 建好的 Floci（`target/quarkus-app`），以及切在 v0.5.0 的 agent-cli-adapters checkout（1.3）；不需要 `ADAPTER_BIN`，主機上也不需要 `claude`、`codex`。Docker Hub 上的 `floci/floci` 都是 native 版；`make docker-build` 會把你在 1.2 建好的 Floci 包成 JVM 映像檔，這個 demo 是在 JVM 映像檔上測的。adapter 的容器指南則是直接用 native 版。

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export FLOCI_SRC=~/workspace/tools/floci-main
export ADAPTER_SRC=~/workspace/tools/agent-cli-adapters
make docker-build              # 先建 floci-cli-backend:local，再建 floci-cli:local
make docker-up                 # 容器 floci-bedrock-demo，只綁 127.0.0.1:4566
make docker-login              # Claude Code：在瀏覽器開網址，把授權碼貼回來
make docker-login CLI=codex    # Codex：在瀏覽器開網址，輸入代碼
make doctor DOCKER=1           # 最後一行要是「可以 demo」
make demo DOCKER=1             # 預演一次：4 個模型回答，最後容器會被刪掉
```

`make docker-login` 用 uid 1001 登入（`docker exec -it -u 1001 ...`）。不要直接用 `docker exec` 登入：那樣會用 root 寫入登入資料，Floci 讀不到，呼叫會回 `AccessDeniedException`。登入資料留在 volume `floci-bedrock-demo-logins`，之後 `make docker-up`、`make demo DOCKER=1` 都不用重新登入。

### 10.2 Demo 當天

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make doctor DOCKER=1
make demo DOCKER=1                             # 或分步：docker-up、tf-apply、tf-check、run、tf-destroy、docker-down
make demo DOCKER=1 KEEP_RUNNING=1              # 停在穩定狀態，接著示範第 4 節
make demo-finish DOCKER=1                      # 第 4 節示範完
```

用 Codex 時，跟第 3 節一樣在 `make doctor`、`make demo` 加 `CLI=codex`。原本的 `tail -f .floci/floci.log` 改成 `docker logs -f floci-bedrock-demo` 看請求。

### 10.3 出問題時

| 症狀 | 原因 | 怎麼處理 |
|---|---|---|
| `AccessDeniedException: ... is not signed in on this machine` | 還沒在容器裡登入，或用 root 登入 | `make docker-status`（Codex 加 `CLI=codex`）；沒登入就 `make docker-login`。用 root 登入過的話：`docker exec -u 0 floci-bedrock-demo chown -R 1001:0 /app/cli-logins` |
| `make docker-build` 失敗，訊息是 `找不到 .../target/quarkus-app` | `FLOCI_SRC` 裡的 Floci 還沒建 | 照 1.2 建好，或把 `FLOCI_SRC` 指到你的 Floci checkout |
| `make docker-up` 失敗，訊息是 `port is already allocated` | 另一個 Floci 或 LocalStack 占用這個 port | 每個 make 指令都加 `FLOCI_PORT=4599` |
| 容器一啟動就停，log 說指令沒有安裝 | 映像檔不是建在有 `cli` backend 的 Floci 映像檔上 | 用 1.2 建好的 Floci 重跑 `make docker-build` |
| `make demo-finish DOCKER=1` 說沒有東西在跑 | 容器已經不在了，資源也跟著不見 | 跑 `make clean` 重設 Terraform state |

Demo 結束後要完全登出：先 `make docker-down`，再 `docker volume rm floci-bedrock-demo-logins`。
