[English](demo-runbook.md) | **繁體中文**

# Demo Runbook：Floci Bedrock cli + agent-cli-adapters

現場示範「用 Terraform 建 Bedrock 資源、程式只換 endpoint，就能在本機呼叫模型，不用等 AWS 權限」。搭配簡報「Floci Bedrock cli 本機開發」使用。

全程約 5 分鐘，會呼叫模型 4 次，用的是你自己的 Claude Code 額度。

## 1. Demo 前一天：準備環境

### 1.1 確認工具都在

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make doctor
```

`make doctor` 會檢查 Java 25、Terraform 1.6 以上、Python 3.9 以上、`claude`、`nc`，以及 `FLOCI_JAR`、`ADAPTER_BIN`、Python 虛擬環境、4566 埠和 Terraform provider。每一項失敗都會印出要怎麼處理，全部通過時最後一行是「可以 demo」。

這時候還沒建 Floci 和 adapter，`FLOCI_JAR`、`ADAPTER_BIN`、虛擬環境會是 FAIL，先照 1.2 到 1.4 做完，1.5 彩排前再跑一次。

Claude Code 的登入狀態沒辦法自動檢查：先手動跑一次 `claude`，確認不用重新登入。

### 1.2 建 Floci JAR（從 main）

正式版 2.6.0 還沒有 `cli` backend，要從 main 建。建在固定位置，不要用暫存目錄，重開機才不會不見。

```bash
mkdir -p ~/workspace/tools && cd ~/workspace/tools
git clone https://github.com/floci-io/floci.git floci-main && cd floci-main
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
ls target/quarkus-app/quarkus-run.jar
```

之後要更新：`git pull` 再重跑 `./mvnw` 那一行。

### 1.3 建 agent-cli-adapters

```bash
cd ~/workspace/tools
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.2.2
mkdir -p ~/bin && go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

### 1.4 建 Python 環境（只要一次）

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make venv
```

### 1.5 彩排一次

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=~/bin/agent-cli-adapters
make doctor        # 最後一行要是「可以 demo」
make demo
```

跑完應該看到 4 段模型回答，最後 Floci 自動停掉。有錯誤看第 5 節。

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

### 預期輸出（步驟 4）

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

模型的回答每次會不一樣，格式相同就是成功。

### 可以順便展示的

```bash
terraform -chdir=terraform output              # Terraform 建出的 profile ARN
tail -f .floci/floci.log                        # 另開一個終端機看 Floci 收到的請求
```

## 4. 一定要先講的限制

被問到時照實回答，不要讓聽眾以為本機等於正式環境。

| 限制 | 原因 | 何時解決 |
|---|---|---|
| 不管 `modelId` 填什麼，都是 Claude Code 的 sonnet 在回答 | 用 profile ARN 呼叫時，Floci 把 ARN 原樣交給 adapter，adapter 認不出是哪個模型，所以啟動時固定帶 `claude,--model,sonnet` | Floci [#11053](https://github.com/floci-io/floci/issues/11053) 加上 adapter 的對應修改 |
| inference profile 是從 Sonnet 4.6 複製 | Floci 的模型目錄還沒有 Sonnet 5.x | 目錄補上後，改 `terraform/variables.tf` 的 `source_inference_profile_id` |
| 沒有 invocation logging | Floci 還不支援 `aws_bedrock_model_invocation_logging_configuration` | Floci [#11054](https://github.com/floci-io/floci/issues/11054) |
| 帶 tools 的請求會被拒絕；guardrail 不會套用 | adapter v0.2.2 不支援 tools；Floci 推論時不評估 guardrail | 工具迴圈和內容過濾仍要在 SIT 用真的 Bedrock 驗 |
| 回答品質不等於正式模型 | 回答的是 Claude Code，不是 Bedrock 上的那個模型 | 本機只驗「流程通不通」，品質評估在 SIT 做 |
| Floci 正式版還沒有 `cli` backend | 功能已合併到 main，還沒發版 | Floci 下一次發版 |

## 5. 出問題時

| 現象 | 原因 | 處理 |
|---|---|---|
| `port 4566 is already in use` | 有別的 Floci 或 LocalStack 在跑 | 每個 make 加 `FLOCI_PORT=4599`，或先停掉另一個 |
| `Floci JAR not found` | `FLOCI_JAR` 路徑錯，或還沒建 | 回到 1.2 |
| `adapter not executable` | `ADAPTER_BIN` 路徑錯 | 回到 1.3，確認 `~/bin/agent-cli-adapters` 存在 |
| `claude CLI not on PATH` | 沒裝或 PATH 沒設 | `which claude`，必要時重開終端機 |
| `Floci exited during startup` | 多半是 JAVA_HOME 不是 25 | 看 `.floci/floci.log`，確認 `JAVA_HOME` |
| `make run` 卡很久 | Claude Code 正在回答，或額度用完 | 等最多 5 分鐘；額度用完就換時間 demo |
| `ValidationException: ... is not a Claude model` | Floci 沒帶 `--model sonnet` 啟動 | 不要覆寫 `CLI_ARGS`，用 `make floci-down` 再 `make floci-up` |
| `ThrottlingException` | Claude Code 額度到上限 | 等額度恢復；demo 前別先把額度用完 |
| `tf-check` 顯示有變更 | Floci 版本跟彩排時不同 | 重建 JAR 後重新彩排，或跳過這一步 |
| Terraform 卡在 init | 第一次要下載 provider | 彩排時先跑過一次，會有快取 |

中途失敗要重來：

```bash
make tf-destroy    # 失敗了也沒關係
make floci-down
make clean         # 清掉 Terraform state 和 .floci/
```

## 6. Demo 結束後

```bash
make floci-down
make clean
```

確認沒有殘留：

```bash
nc -z 127.0.0.1 4566 && echo "還有服務在 4566" || echo "已清乾淨"
```

## 7. 安全提醒

- Floci 只聽 `127.0.0.1`。不要把 `QUARKUS_HTTP_HOST` 改成 `0.0.0.0`，否則連得到這個 port 的人都能用你的 Claude Code 登入送請求。
- 憑證一律用 `test`／`test`，不要在這個 repo 放真的 AWS 金鑰。
- 投影時不要開 `~/.claude` 或任何登入資料的視窗。
