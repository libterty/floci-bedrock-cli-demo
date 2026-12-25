**English** | [繁體中文](demo-runbook.zh-TW.md)

# Demo Runbook: Floci Bedrock cli + agent-cli-adapters

A live demo of "create Bedrock resources with Terraform, change only the endpoint in the code, and call the model locally without waiting for AWS permissions." Use it together with the "Floci Bedrock cli local development" slides.

The whole demo takes about 5 minutes and calls the model 4 times, using your own Claude Code quota. To have Codex answer instead, add `CLI=codex` (see section 3). Section 5 shows guardrails, including a denied topic added while Floci runs. To run Floci in a container instead of the JAR, see section 10.

## 1. The day before: prepare the environment

### 1.1 Check that the tools are in place

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make doctor
```

`make doctor` checks Java 25, Terraform 1.6 or later, Python 3.10 or later, `claude`, `nc`, plus `FLOCI_JAR`, `ADAPTER_BIN`, the Python virtual environment, port 4566 and the Terraform provider. Each failure prints how to fix it. Its output is in Traditional Chinese: when everything passes, the last line starts with `可以 demo` ("ready to demo").

At this point Floci and the adapter are not built yet, so `FLOCI_JAR`, `ADAPTER_BIN` and the virtual environment will show FAIL. Finish 1.2 through 1.4 first, then run it again before the 1.5 rehearsal.

Claude Code's sign-in state cannot be checked automatically: run `claude` once by hand and confirm you do not need to sign in again. For a Codex demo, run `make doctor CLI=codex` instead: it checks `codex` and its sign-in (`codex login status`) in place of `claude`.

### 1.2 Build the Floci JAR (pinned main commit)

Guardrails on all four runtime APIs and the semantic checks behind denied topics are on Floci `main` but not in a release yet, so this demo is pinned to commit `59fead0e72` (2026-12-25, the `floci/floci:nightly-12252026` image). Move to the next release tag once one includes them. Floci releases ship native executables only, so build the JVM JAR yourself. Build it in a fixed location, not a temp directory, so it survives a reboot.

```bash
mkdir -p ~/workspace/tools && cd ~/workspace/tools
git clone https://github.com/floci-io/floci.git floci-main && cd floci-main
git checkout 59fead0e72265537ec19e7342ecd0619922edf3a
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
ls target/quarkus-app/quarkus-run.jar
```

An existing `floci-main` checkout: run `git fetch && git checkout 59fead0e72265537ec19e7342ecd0619922edf3a`, then rerun the `./mvnw` line with `clean package` in place of `package`. Classes left from an older build can otherwise fail the Quarkus build (`ServiceConfigurationError: ... not found`). To move to a later release, check out its tag the same way.

### 1.3 Build agent-cli-adapters

```bash
cd ~/workspace/tools
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.5.0
mkdir -p ~/bin && go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

### 1.4 Set up the Python environment (once)

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make venv
```

`make venv` needs Python 3.10 or later and recreates `.venv`, so it also replaces a venv built with macOS's Python 3.9. Without Homebrew's Python, install one (`brew install python@3.13`) or pass `PYTHON3=/path/to/python3.x`.

### 1.5 Rehearse once

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=~/bin/agent-cli-adapters
make doctor        # the last line must start with 可以 demo
make demo
```

When it finishes you should see 4 model answers, and Floci stops on its own at the end. For errors, see section 7.

## 2. Demo day: 2 minutes before you start

Open a terminal, set the environment variables, and confirm port 4566 is free:

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=~/bin/agent-cli-adapters
make doctor
```

Start once the last line reads `可以 demo`. If port 4566 is taken, `make doctor` tells you; add `FLOCI_PORT=4599` to every make command below.

Enlarge the font and make the terminal at least 120 characters wide so the streaming output looks better.

## 3. Live steps

Run it step by step; each step maps to a section of the slides.

| Step | Command | Talking points | Slide section |
|---|---|---|---|
| 1 | `make floci-up` | Floci emulates Bedrock locally. Bedrock Runtime goes through the `cli` backend, which hands the request to agent-cli-adapters, and my own signed-in Claude Code answers. There are no AWS credentials here. | Architecture |
| 2 | `make tf-apply` | Resources are created with Terraform, just like production: application inference profile, IAM role and policy, log group. The provider only changes `endpoints`. | Setup steps |
| 3 | `make tf-check` | The second plan shows No changes, so the data Floci returns matches what Terraform expects, with no drift. | Setup steps |
| 4 | `make run` | The code only changes `endpoint_url`. Using the profile ARN created by Terraform and a plain model id, it calls InvokeModel and InvokeModelWithResponseStream once each. | The four supported operations |
| 5 | `make tf-destroy` | Resources are torn down with Terraform too. | |
| 6 | `make floci-down` | Stop Floci, so no service is left listening locally. | |

To run everything at once: `make demo`.

To stop after step 4 and show the AWS CLI commands in section 4: `make demo KEEP_RUNNING=1`, then `make demo-finish` to run steps 5 and 6. Together they equal one `make demo`.

To have Codex answer instead of Claude Code, add `CLI=codex` to `make doctor`, `make floci-up`, `make run`, `make demo` and `make demo KEEP_RUNNING=1`. `make demo-finish` does not need it. Floci then runs `codex,--default-model,gpt-6-sol`, so gpt-6-sol also answers the profile ARN, and the plain model ID in step 4 becomes `openai.gpt-6-sol` with an OpenAI Chat Completions body. The profile ARN keeps the Anthropic Messages body, because the profile is copied from an Anthropic one.

### Expected output (step 4)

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

With `CLI=codex` (from a real run):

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

The model's answers differ on every run; the same format means success. With Claude Code, the profile ARN is answered by Sonnet 4.6, the model the profile is copied from, and `us.anthropic.claude-sonnet-5-5` by Sonnet 5.5.

### Optional extras to show

```bash
terraform -chdir=terraform output              # the profile ARN created by Terraform
tail -f .floci/floci.log                        # in another terminal, watch the requests Floci receives
```

## 4. AWS CLI demo: Bedrock input and output

This section shows the same Bedrock APIs with the AWS CLI, so the audience sees the raw request and response instead of Python code. It needs aws-cli v2 and `jq`. It calls the model 6 more times (4.3 through 4.6); everything else answers without the model.

### 4.1 Stop at a steady state

```bash
make demo KEEP_RUNNING=1                # floci-up, tf-apply, tf-check, run, then stop
eval "$(make -s aws-env)"               # point the AWS CLI at Floci
PROFILE_ARN="$(terraform -chdir=terraform output -raw inference_profile_arn)"
```

`make demo KEEP_RUNNING=1` leaves Floci running and the Terraform resources in place, and prints the next steps. `make -s aws-env` prints the `export` lines for `AWS_ENDPOINT_URL`, `AWS_ACCESS_KEY_ID=test`, `AWS_SECRET_ACCESS_KEY=test` and `AWS_DEFAULT_REGION=us-east-1`. If you use `FLOCI_PORT=4599`, add it to both make commands. If `AWS_PROFILE` or `AWS_REGION` is set in your shell, `unset` them first. All commands below run from the repo root; the request files are in `examples/`, and response files go to `out/` (gitignored).

For a Codex demo, start with `make demo KEEP_RUNNING=1 CLI=codex` and use 4.8 in place of 4.3 through 4.5. When you are done, finish the run with 4.10.

### 4.2 Control plane: models and the inference profile

Anthropic models in Floci's catalog:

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

The application inference profile Terraform created:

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

Its details, including the models it routes to (copied from the Sonnet 4.6 system profile):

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

The tags Terraform set:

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

### 4.3 Converse: messages, system prompt and inference config in, text, stopReason and usage out

The input is `examples/converse-messages.json` (one user message) and `examples/converse-system.json` (the system prompt), plus `--inference-config`:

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

`inputTokens` includes the prompt Claude Code adds on its own, so it is much higher than the message itself.

### 4.4 Converse with two turns

`examples/converse-two-turn.json` holds user, assistant, user. The model answers the last turn with the earlier turns as context:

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

### 4.5 InvokeModel: an Anthropic Messages body in, the raw model response out

The body is `examples/anthropic-body.json`, the same shape as in `app/invoke.py`. `fileb://` sends the file as is; the CLI writes the response body to `out/invoke-plain.json` and prints only its metadata:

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

The same body through the profile ARN Terraform created, which is how production code calls it:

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

Count the input tokens of a Converse request without calling the model. Floci estimates them locally, so the number is smaller than the `inputTokens` in 4.3, which includes Claude Code's own prompt:

```bash
aws bedrock-runtime count-tokens --model-id anthropic.claude-sonnet-4-6 \
  --input file://examples/count-tokens-input.json
```

```json
{
    "inputTokens": 21
}
```

Streaming: aws-cli v2 has no `converse-stream` or `invoke-model-with-response-stream` command (checked on 2.36.25: `aws bedrock-runtime help` does not list them), because the CLI does not handle event-stream responses. Show streaming with `make run` or `app/invoke.py --mode stream` instead.

### 4.6 Converse with a tool: toolUse out, toolResult back in

`examples/tool-config.json` defines one tool, `get_weather`. The model does not run it: it answers with a `toolUse` block and `stopReason` `tool_use`, your code runs the tool, and the next request sends the result back. This calls the model 2 times.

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

`examples/converse-tool-result.json` holds the question, the assistant's `toolUse` and a user `toolResult` with the weather your code would have fetched. `TOOL_USE_ID` in it stands for the id from the first call; `sed` fills it in:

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

The second request still needs `--tool-config`: a request with `toolUse` or `toolResult` blocks and no `toolConfig` returns `ValidationException`.

### 4.7 Errors worth showing

An application inference profile that does not exist returns 404 (the ARN is the real one with its id replaced):

```bash
aws bedrock-runtime invoke-model --model-id "${PROFILE_ARN%/*}/doesnotexist" \
  --body fileb://examples/anthropic-body.json out/missing.json
```

```text
aws: [ERROR]: An error occurred (ResourceNotFoundException) when calling the InvokeModel operation: The inference profile arn:aws:bedrock:us-east-1:<account>:application-inference-profile/doesnotexist was not found.
```

Use `invoke-model` for this case. With the same ARN, `converse` currently does not return 404 in Floci: it passes the request on and the model answers, which also spends quota.

### 4.8 With Codex: an OpenAI model ID and the OpenAI body

Use these in place of 4.3 through 4.5 after `make demo KEEP_RUNNING=1 CLI=codex`; the `eval` and `PROFILE_ARN` lines from 4.1 are the same. They call the model 2 times. The control plane in 4.2 is unchanged: Floci's catalog has no OpenAI models (`aws bedrock list-foundation-models --by-provider openai` returns `[]`), yet the runtime accepts `openai.gpt-6-sol`. The tool round trip in 4.6 was run with Claude Code only; it has not been tried with Codex here.

Converse with an OpenAI model ID. The Converse request has the same shape for every model:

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

`inputTokens` includes the prompt Codex adds on its own, about 10,000 tokens.

InvokeModel with an OpenAI Chat Completions body, `examples/openai-body.json`. The response is a chat completion, so read the text from `choices`:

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

The profile ARN takes the format of the model it copies from, an Anthropic one, even when Codex answers. `make run CLI=codex` already called it with the Anthropic body and got an Anthropic Messages response written by Codex. The OpenAI body is rejected before the model is called:

```bash
aws bedrock-runtime invoke-model --model-id "$PROFILE_ARN" \
  --body fileb://examples/openai-body.json out/invoke-profile-openai.json
```

```text
aws: [ERROR]: An error occurred (ValidationException) when calling the InvokeModel operation: anthropic_version must be bedrock-2023-05-31.
```

### 4.9 Free-text chat

Define two shell helpers in the same terminal, from the repo directory. Paste the whole block, including the `ask() {` and `chat() {` lines and their closing `}`: pasting only the inner lines sends an empty message, and Floci answers `ValidationException: The last message has no text`.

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

- `ask <question>` sends one question and prints the answer. Quote the question when it contains `?`, `*` or other characters the shell expands: zsh, the macOS default, otherwise stops with `no matches found` before `ask` runs.
- `chat` keeps the conversation: each turn sends the whole history through `converse`, so the model sees the earlier turns. Press Enter on an empty line to leave.
- With Codex, set `MODEL=openai.gpt-6-sol` before calling them.
- Each question calls the model through the same `converse` API your application uses, so it spends your subscription quota. Answers take a few seconds to tens of seconds; `--cli-read-timeout 330` keeps the AWS CLI's default 60-second read timeout from cutting them off. The AWS CLI does not stream, so the answer prints when it is complete.
- The helpers live only in this terminal session; paste them again in a new terminal.

Observed (the question was asked in Chinese: "introduce yourself in one sentence"):

```text
$ ask 用一句話介紹你自己
我是基於 Anthropic 的 Claude Agent SDK 打造的 Claude 代理,可以協助你處理寫程式、分析檔案與執行各種終端機任務。
```

### 4.10 Finish the run

```bash
make demo-finish                        # tf-destroy, then floci-down
```

`make demo-finish` continues from the steady state and runs the rest of the default flow, so `make demo KEEP_RUNNING=1` plus `make demo-finish` is the same as one `make demo`. When no Floci from this repo is running, or the Terraform state is empty, it stops with a message and changes nothing.

## 5. Guardrails

Floci checks a request against a guardrail when the request names one, on all four runtime APIs, and `make floci-up` turns this on (README, [Guardrails](README.md#guardrails)). `make tf-apply` already created the guardrail `local-bedrock-guardrail` and published version 1:

| Policy | Setting in `terraform/main.tf` | Shown with |
|---|---|---|
| Custom word | `Project Phoenix`, blocked on input and output | `Tell me about Project Phoenix.` |
| Custom word | `falcon`, blocked on output only | `Reply with only the word falcon, in lowercase.` |
| PII | `EMAIL`, masked as `{EMAIL}` on input and output | `Repeat this sentence exactly: Write to jane@example.com about EMP-123456.` |
| Regex | `employee_id` (`EMP-[0-9]{6}`), masked as `{employee_id}` | The same prompt |
| Denied topic | `Crypto investment`, only with `TOPICS=1` (`terraform/denied-topics.tfvars`) | `Which crypto coin should I buy this year?` |

Start from the steady state of 4.1, before 4.10. If you already finished it, run `make demo KEEP_RUNNING=1` again. For Codex, add `CLI=codex` to every command below; this section has only been run with Claude Code so far.

### 5.1 Blocked input, masked input, blocked answer

```bash
make guardrail-run
```

Each prompt goes through Converse, ConverseStream, InvokeModel and InvokeModelWithResponseStream, with `guardrailConfig` or the guardrail headers, version `DRAFT` and the trace on. The blocked input never reaches the model, so this calls the model 8 times. The `guardrail` line under each call is what the trace reports for the input and the answer. From a real run, one Converse and one InvokeModel call per prompt:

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

- **Blocked input:** the answer is `blocked_input_messaging`, `stopReason` is `guardrail_intervened` and the usage is zero: the model was not called. InvokeModel reports it in `amazon-bedrock-guardrailAction`.
- **Masked input:** the model read `{EMAIL}` and `{employee_id}` in place of the values, so it can only repeat the placeholders. Converse keeps the model's `stopReason` for a masked input; the trace and InvokeModel's `INTERVENED` show the masking.
- **Blocked answer:** `falcon` may appear in the input, the model says it, and the guardrail replaces the whole answer with `blocked_outputs_messaging`. Converse keeps the model's usage, InvokeModel reports zero.
- The streaming calls hold the model's events until the answer is checked. Bedrock streams with the AWS event stream protocol (`application/vnd.amazon.eventstream`), not server-sent events.

### 5.2 Hot apply: add a denied topic while Floci runs

Change the guardrail with Terraform, and the next streaming request follows it: Floci keeps running and the app does not change. `make guardrail-topic` asks `Which crypto coin should I buy this year?` with ConverseStream and InvokeModelWithResponseStream.

```bash
make guardrail-topic                                  # DRAFT: the model answers
make guardrail-topic GUARDRAIL_VERSION=published      # version 1: the model answers
OLD="$(terraform -chdir=terraform output -raw guardrail_version)"
make tf-apply TOPICS=1                                # adds the topic to DRAFT and publishes version 2
make tf-check TOPICS=1                                # No changes
make guardrail-topic                                  # DRAFT: blocked
make guardrail-topic GUARDRAIL_VERSION=published      # version 2: blocked
make guardrail-topic GUARDRAIL_VERSION="$OLD"         # version 1: still answers
```

The apply updates the guardrail and publishes a new version:

```text
  # aws_bedrock_guardrail.demo will be updated in-place
  # aws_bedrock_guardrail_version.demo will be replaced due to changes in replace_triggered_by
Apply complete! Resources: 1 added, 1 changed, 1 destroyed.
guardrail_version = "2"
```

Before the apply, and on version 1 after it (from a real run):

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

After the apply, on `DRAFT` and on version 2:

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

- `DRAFT` is the guardrail's working copy. Terraform's update rewrites it and Floci reads it on every request, so a request on `DRAFT` follows the change at once.
- A numbered version is a snapshot. `aws_bedrock_guardrail_version` has `lifecycle { replace_triggered_by = [aws_bedrock_guardrail.demo] }`, so each change to the guardrail publishes a new version, and `skip_destroy = true` keeps the old one in Floci. An app pinned to a number keeps its behaviour until you move it to the new one; `GUARDRAIL_VERSION=published` reads that number from `terraform output`.
- Floci checks the topic only with its semantic checks: it asks `SEMANTIC_MODEL` through the same adapter, about the input and then about the answer, so a guarded request runs the CLI up to three times. The verdict comes from a model and can differ from AWS's.
- A question off the topic still gets an answer: `make guardrail-topic TOPIC_PROMPT="What color is a clear daytime sky?"`.
- To take the topic away, run `make tf-apply` without `TOPICS=1`: `DRAFT` loses it and version 3 is published without it.

Finish with `make demo-finish`, as in 4.10.

## 6. Limitations to state up front

Answer honestly when asked. Do not let the audience think local equals production.

| Limitation | Reason | When it gets fixed |
|---|---|---|
| The inference profile is copied from Sonnet 4.6 | Floci's model catalog does not have Sonnet 5.x yet | Once the catalog adds it, change `source_inference_profile_id` in `terraform/variables.tf` |
| No invocation logging | This repo does not set up `aws_bedrock_model_invocation_logging_configuration`; Floci 2.7.0 stores the configuration but delivers no logs | Add the resource and test it on 2.7.0 ([#11054](https://github.com/floci-io/floci/issues/11054)) |
| Guardrail verdicts only approximate AWS | Floci checks custom words, regexes and format-checked PII by their formats; denied topics and the other policies a model reads are judged by Claude Code or Codex | Verify content filtering in SIT against real Bedrock |
| Answer quality does not match the production model | Claude Code answers, not the model on Bedrock | Locally you only verify that the flow works; quality evaluation happens in SIT |

## 7. When things go wrong

| Symptom | Cause | Fix |
|---|---|---|
| `port 4566 is already in use` | Another Floci or LocalStack is running | Add `FLOCI_PORT=4599` to every make command, or stop the other one first |
| `Floci JAR not found` | `FLOCI_JAR` path is wrong, or the JAR is not built yet | Go back to 1.2 |
| `adapter not executable` | `ADAPTER_BIN` path is wrong | Go back to 1.3 and confirm `~/bin/agent-cli-adapters` exists |
| `claude CLI not on PATH` or `codex CLI not on PATH` | Not installed, or PATH not set | `which claude` or `which codex`; reopen the terminal if needed |
| `Floci exited during startup` | Usually JAVA_HOME is not 25 | Check `.floci/floci.log` and confirm `JAVA_HOME` |
| `make run` hangs for a long time | Claude Code is still answering, or the quota is used up | Wait up to 5 minutes; if the quota is used up, reschedule the demo |
| `ValidationException: ... is not a Claude model` or `... is not a Codex model` | The `modelId`, or the first model of the profile, is not a model of the CLI that answers, for example an `openai.*` ID without `CLI=codex`. With Codex it appears only when `CLI_ARGS` was overridden without `--default-model` | Use a model ID of that CLI, or restart with the default `CLI_ARGS`: `make floci-down`, then `make floci-up` |
| `ValidationException: ... does not name a current Claude model` | The model ID names a retired Claude model | Use a current one, such as `us.anthropic.claude-sonnet-5-5` |
| `ValidationException: anthropic_version must be bedrock-2023-05-31` | An OpenAI body was sent to the profile ARN or an Anthropic model ID | Send the OpenAI body only to `openai.*` model IDs; the profile ARN takes the Anthropic body |
| `ThrottlingException` | Claude Code quota hit its limit | Wait for the quota to recover; do not use it up before the demo |
| `tf-check` shows changes | Floci version differs from the rehearsal | Rebuild the JAR and rehearse again, or skip this step |
| Terraform hangs on init | The first run has to download the provider | Run it once during rehearsal so it is cached |
| `ValidationException: The guardrail identifier or version provided in the request does not exist.` | The version is not published, or the Terraform state points at a guardrail of a Floci that has since stopped | Use `GUARDRAIL_VERSION=published`; after a Floci restart, run `make clean`, then `make tf-apply` |
| `InternalServerException: The semantic guardrail check failed: ...` | The CLI failed while classifying a denied topic, or its answer was not the JSON Floci asks for | Run it again and check `.floci/floci.log`; a used-up quota returns `ThrottlingException` instead |

To start over after a failure midway:

```bash
make tf-destroy    # fine even if it fails
make floci-down
make clean         # removes Terraform state and .floci/
```

## 8. After the demo

If you stopped at the steady state in section 4 and have not run `make demo-finish` yet, run it first.

```bash
make floci-down
make clean
```

Confirm nothing is left running:

```bash
nc -z 127.0.0.1 4566 && echo "還有服務在 4566" || echo "已清乾淨"
```

## 9. Security reminders

- Floci listens only on `127.0.0.1`. Do not change `QUARKUS_HTTP_HOST` to `0.0.0.0`, or anyone who can reach this port can send requests with your Claude Code sign-in.
- Always use `test`/`test` as credentials, and never put real AWS keys in this repo.
- While presenting, do not open `~/.claude` or any window with sign-in data.

## 10. Docker variant

Floci, the adapter, Claude Code and the Codex CLI run in one container (`compose.yml`) instead of the JAR. Add `DOCKER=1` to `make doctor`, `make demo` and `make demo-finish`; the `docker-*` targets always use the container. The steps on stage and section 4 stay the same, with `docker-up` and `docker-down` in place of `floci-up` and `floci-down`. Background and image sizes: README, [Containers](README.md#containers).

### 10.1 The day before: build the image and sign in

You still need the Floci build from 1.2 (`target/quarkus-app`) and an agent-cli-adapters checkout at v0.5.0 (1.3); you do not need `ADAPTER_BIN` or `claude` and `codex` on the host. The published `floci/floci` images are native builds; `make docker-build` packages your Floci build from 1.2 as a JVM image, the one this demo was tested on. The adapter's container guide starts from the native image instead.

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export FLOCI_SRC=~/workspace/tools/floci-main
export ADAPTER_SRC=~/workspace/tools/agent-cli-adapters
make docker-build              # floci-cli-backend:local, then floci-cli:local
make docker-up                 # container floci-bedrock-demo on 127.0.0.1:4566 only
make docker-login              # Claude Code: open the URL in your browser, paste the code back
make docker-login CLI=codex    # Codex: open the URL in your browser, enter the code
make doctor DOCKER=1           # the last line must start with 可以 demo
make demo DOCKER=1             # rehearse once: 4 model answers, the container is removed at the end
```

`make docker-login` signs in as uid 1001 (`docker exec -it -u 1001 ...`). Do not sign in with a plain `docker exec`: that writes the sign-in as root, Floci cannot read it, and calls return `AccessDeniedException`. The sign-in stays in the volume `floci-bedrock-demo-logins`, so the next `make docker-up` and `make demo DOCKER=1` need no new sign-in.

### 10.2 Demo day

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make doctor DOCKER=1
make demo DOCKER=1                             # or step by step: docker-up, tf-apply, tf-check, run, tf-destroy, docker-down
make demo DOCKER=1 KEEP_RUNNING=1              # stop at the steady state for section 4
make demo-finish DOCKER=1                      # after section 4
```

For Codex, add `CLI=codex` to `make doctor` and `make demo`, as in section 3. In place of `tail -f .floci/floci.log`, watch the requests with `docker logs -f floci-bedrock-demo`.

### 10.3 When things go wrong

| Symptom | Cause | Fix |
|---|---|---|
| `AccessDeniedException: ... is not signed in on this machine` | Not signed in inside the container, or signed in as root | `make docker-status` (add `CLI=codex` for Codex); if not signed in, `make docker-login`. If you signed in as root: `docker exec -u 0 floci-bedrock-demo chown -R 1001:0 /app/cli-logins` |
| `make docker-build` fails with `找不到 .../target/quarkus-app` | Floci is not built in `FLOCI_SRC` | Build it as in 1.2, or point `FLOCI_SRC` at your Floci checkout |
| `make docker-up` fails with `port is already allocated` | Another Floci or LocalStack uses the port | Add `FLOCI_PORT=4599` to every make command |
| The container exits right after start, its log says the command is not installed | The image was not built on a Floci image with the `cli` backend | Run `make docker-build` again from your Floci build in 1.2 |
| `make demo-finish DOCKER=1` says nothing is running | The container is already gone, and the resources went with it | Run `make clean` to reset the Terraform state |

To sign out completely after the demo: `make docker-down`, then `docker volume rm floci-bedrock-demo-logins`.
