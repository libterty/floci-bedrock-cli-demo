**English** | [繁體中文](README.zh-TW.md)

<p align="center">
  <strong>local-bedrock-floci</strong>
</p>

<p align="center">
  <strong>Develop against Bedrock locally, without waiting for AWS permissions.</strong><br />
  Terraform and boto3 talk to a local Floci, and your own signed-in Claude Code or Codex writes the answers.<br />
  Nothing on the path touches AWS.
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
  <a href="#quick-start">Quick Start</a> ·
  <a href="#why">Why?</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="#make-targets">Make targets</a> ·
  <a href="#configuration">Configuration</a> ·
  <a href="#known-limitations">Limitations</a> ·
  <a href="#security">Security</a> ·
  <a href="#license">License</a>
</p>

---

<a id="what-is-this"></a>
## What is this?

A small demo that lets you build and test code that calls Amazon Bedrock on your own machine. Terraform creates a Bedrock application inference profile, an IAM role and policy, and a log group on a local [Floci](https://github.com/floci-io/floci). Then boto3 calls `InvokeModel` and `InvokeModelWithResponseStream`, and the answers come from your own signed-in Claude Code.

It is for developers who need a model call during local development but do not yet have an AWS role with Bedrock invoke permissions, or who do not want every eval run and prompt retry billed per token.

Nothing about your code changes shape. The application changes only `endpoint_url`, and Terraform changes only the provider block (`endpoints` plus dummy `test`/`test` keys).

<a id="quick-start"></a>
## Quick Start

You need a Floci JAR built from Floci `main` at commit `59fead0e72` and the agent-cli-adapters binary first; see [Build the prerequisites](#build-the-prerequisites).

```bash
export FLOCI_JAR=/path/to/floci/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=$HOME/bin/agent-cli-adapters
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home

make venv
make doctor
make demo
```

`make doctor` checks tools, versions, `FLOCI_JAR`, `ADAPTER_BIN` and the port, and exits non-zero if anything must be fixed first. `make demo` runs `floci-up`, `tf-apply`, `tf-check`, `run`, `tf-destroy` and `floci-down` in order. `make doctor` and `make help` print their output in Traditional Chinese.

`make demo` calls the model 4 times (InvokeModel and streaming once each, for both the inference profile ARN and a plain model ID), using your Claude Code quota. If port 4566 is taken, add `FLOCI_PORT=4599` to every make command.

Expected output from `make run` (from a real run):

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

The `modelId` decides which model answers: the profile ARN goes to Claude Code's claude-sonnet-4-6, the model the profile is copied from, and `us.anthropic.claude-sonnet-5-5` to Sonnet 5.5. A retired Claude model ID is rejected.

<a id="use-codex-instead"></a>
### Use Codex instead

Add `CLI=codex` and your signed-in Codex CLI answers instead of Claude Code:

```bash
make doctor CLI=codex
make demo CLI=codex
make demo KEEP_RUNNING=1 CLI=codex      # or stop at the steady state, then make demo-finish
```

`CLI=codex` starts Floci with `CLI_ARGS=codex,--default-model,gpt-6-sol` and sets `PLAIN_MODEL` to `openai.gpt-6-sol`. `openai.gpt-6-sol` maps to gpt-6-sol directly; `--default-model` has gpt-6-sol also answer model IDs that are not Codex models, such as the profile ARN copied from Sonnet 4.6. Without it the adapter returns `ValidationException: ... is not a Codex model` for those. An explicit `CLI_ARGS` or `PLAIN_MODEL` still wins. `make doctor CLI=codex` checks `codex` and its sign-in (`codex login status`) instead of `claude`.

Floci picks the InvokeModel body format from the model ID, and `app/invoke.py` does the same: an OpenAI Chat Completions body for `openai.*` IDs, an Anthropic Messages body otherwise. Floci's model catalog has no OpenAI system inference profile to copy from, so the Terraform profile stays copied from Sonnet 4.6. Calls through its ARN keep the Anthropic Messages format, and Codex writes the answer. `app/invoke.py --body-format anthropic|openai` overrides the choice.

Expected output from `make run CLI=codex` (from a real run). The calls use your Codex quota, and Codex's own prompt adds about 10,000 input tokens to each call:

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

For the full live demo flow and troubleshooting, see [demo-runbook.md](demo-runbook.md).

<a id="why"></a>
## Why?

Calling a model during local development has two blockers today: new team members wait for an AWS role with Bedrock invoke permissions and a working aws-vault setup, and every local test spends real tokens.

| | Real AWS Bedrock | This setup |
|---|---|---|
| AWS role with Bedrock invoke permissions | Required | Not needed; keys are `test`/`test` and Floci does not check them |
| Per-token cost | Billed per token | None; uses your Claude Code subscription quota |
| Works without reaching AWS | No | Yes (Claude Code itself still needs its own network access) |
| Same application code | Yes | Yes; only `endpoint_url` changes |
| Terraform reuse | Yes | Same resources; only the provider block changes |
| IAM policy enforced on invoke | Yes | No; Floci stores the role and policy but does not check them by default |
| Answer quality matches the production model | Yes | No; Claude Code answers. The `modelId` picks the CLI model (a profile ARN by its first model), not the model on Bedrock |
| Tools and guardrails | Yes | Tools yes (tested with Claude Code): the model asks for a tool and your code runs it. Guardrails yes, approximated: Floci checks custom words, regexes and format-checked PII itself, and asks Claude Code or Codex about denied topics, content filters, PII that needs context and contextual grounding. See [Guardrails](#guardrails) |

Locally you verify that the path works, tool round trips and guardrail interventions included. Quality and the final guardrail verdicts still need real Bedrock.

<a id="architecture"></a>
## Architecture

```mermaid
flowchart TB
    App["app/invoke.py<br/>(boto3)"]
    TF["terraform/<br/>(hashicorp/aws)"]
    subgraph Floci ["Floci<br/>127.0.0.1:4566"]
        Conv["Converse<br/>ConverseStream<br/>Converse body"]
        Inv["InvokeModel<br/>and its stream<br/>variant<br/>Anthropic or<br/>OpenAI body"]
        Tr["translate<br/>the body to<br/>Converse"]
        G["guardrail<br/>if the request<br/>names one"]
        Cli["cli backend:<br/>starts the<br/>command"]
        CP["bedrock<br/>control plane<br/>iam, sts, logs"]
    end
    Adapter["agent-cli-<br/>adapters<br/>v0.5.0"]
    Claude["claude<br/>or codex<br/>(your sign-in)"]
    App -->|"converse"| Conv
    App -->|"invoke_model"| Inv
    Inv --> Tr --> G
    Conv --> G
    G --> Cli
    Cli -->|"stdin: one JSON,<br/>operation Converse<br/>or ConverseStream"| Adapter
    Adapter -.->|"stdout:<br/>ConverseStream<br/>JSONL"| Cli
    Adapter --> Claude
    TF -->|"provider<br/>endpoints"| CP
```

InvokeModel and Converse are two separate Bedrock APIs, `POST /model/{id}/invoke` and `POST /model/{id}/converse`, and the caller picks one; neither calls the other. An InvokeModel body is in the model's own format, a Converse body in AWS's format for every model. Floci turns an InvokeModel body into a Converse request itself, inside the `cli` backend, so agent-cli-adapters speaks only one protocol and cannot tell which API the caller used.

`app/invoke.py` stands in for your application's model call, for example an agent's InvokeModel step. The application never runs agent-cli-adapters: Floci starts it for each request. By default Floci listens only on `127.0.0.1`.

Key boto3 settings in `app/invoke.py`:

```python
boto3.client("bedrock-runtime", endpoint_url="http://localhost:4566", region_name="us-east-1",
             aws_access_key_id="test", aws_secret_access_key="test",
             config=Config(read_timeout=330, retries={"total_max_attempts": 1}))
```

- `read_timeout` must be larger than Floci's `floci.services.bedrock-runtime.cli.request-timeout-seconds` (default 300).
- `total_max_attempts=1` turns off retries; `max_attempts=1` still makes one extra attempt and spends quota twice.

### Request flow

Links point to Floci `59fead0e72`, the commit this demo pins.

**Converse and ConverseStream**

1. [BedrockRuntimeController.java:69](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeController.java#L69) parses the body and checks `messages` and `toolConfig`.
2. With guardrails on and a `guardrailConfig` in the body, [BedrockRuntimeService.java:51](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeService.java#L51) checks the input first, and the answer once it comes back. A blocked input gets the guardrail's answer, and no command starts.
3. [CliBackend.java:131](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L131) looks up an application inference profile's model IDs (an unknown profile is a 400), then [CliBackend.java:355](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L355) waits for a free slot, starts the command and writes the request to its stdin.

**InvokeModel and InvokeModelWithResponseStream**

1. [BedrockRuntimeController.java:84](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeController.java#L84) reads the guardrail headers (`X-Amzn-Bedrock-GuardrailIdentifier`, `X-Amzn-Bedrock-GuardrailVersion`) and keeps the body as bytes.
2. [CliBackend.java:191](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L191) picks the body format by model ID in [InvokeModelFormat.java:54](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/InvokeModelFormat.java#L54): Anthropic Messages for `anthropic` models, OpenAI Chat Completions for `openai` models, a 400 for any other. Then it translates the body to a Converse request.
3. With guardrails on and a guardrail header, [BedrockRuntimeService.java:65](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/BedrockRuntimeService.java#L65) checks the translated input through [InvokeModelGuard.java:79](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/InvokeModelGuard.java#L79), as for Converse.
4. The same [CliBackend.java:355](https://github.com/floci-io/floci/blob/59fead0e72265537ec19e7342ecd0619922edf3a/src/main/java/io/floci/aws/services/bedrockruntime/backend/CliBackend.java#L355) starts the command. Its stdin says `Converse`, or `ConverseStream` for the stream variant.
5. The Converse answer goes back into the body's format, and the token counts go in the response headers.

Both paths write the same stdin:

```json
{"protocolVersion": 1, "operation": "Converse", "requestId": "<uuid>", "modelId": "us.anthropic.claude-sonnet-5-5",
 "request": {"messages": [...], "system": [...], "inferenceConfig": {...}}}
```

The command answers with one ConverseStream event per line, also for Converse and InvokeModel: Floci builds the single response from them.

<a id="what-it-demonstrates"></a>
## What it demonstrates

| File | Contents | Status |
|---|---|---|
| `terraform/main.tf` | `aws_bedrock_inference_profile`, `data aws_bedrock_inference_profile` | Works: apply, second plan with no changes, destroy |
| `terraform/main.tf` | `aws_iam_role`, `aws_iam_policy` (with a `bedrock:InferenceProfileArn` condition), attachment | Works; by default Floci does not use it to check permissions |
| `terraform/main.tf` | `aws_cloudwatch_log_group` | Works |
| `app/invoke.py` | boto3 `invoke_model`, `invoke_model_with_response_stream`, Anthropic Messages or OpenAI Chat Completions body by model ID | Works |
| `terraform/main.tf` | `aws_bedrock_guardrail` (custom words, a regex, `EMAIL` masked, denied topics from the `denied_topics` variable) and `aws_bedrock_guardrail_version`, replaced when the guardrail changes | Works: apply, second plan with no changes, a new version on each change, destroy |
| `app/invoke.py` | `--api converse` or `all` adds boto3 `converse` and `converse_stream`; `--guardrail-id` applies a guardrail to all four | Works; see [Guardrails](#guardrails) |

<a id="guardrails"></a>
## Guardrails

`make floci-up` starts Floci with `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_ENABLED=true`, `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS=cli` and `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS_MODEL_ID` set to `SEMANTIC_MODEL`. A request is checked only when it names a guardrail (`guardrailConfig` on Converse, the guardrail headers on InvokeModel), so `make run` behaves as before.

- Floci itself checks custom words, regexes and the PII types whose format is documented, such as `EMAIL`.
- Denied topics, content filters, PII that needs context (such as `NAME`) and contextual grounding are read by a model: Floci sends a classification request through the same `cli` command, for `SEMANTIC_MODEL`, on your quota. A verdict approximates AWS's and can change between runs, so treat it as a development aid, not a security control.
- Managed word lists and images are not checked, and the account's enforced guardrails are not applied.

The walkthrough, a blocked input, a masked input, a blocked answer and a denied topic added with `terraform apply` while Floci keeps running, is in [demo-runbook.md section 5](demo-runbook.md#5-guardrails).

<a id="requirements"></a>
## Requirements

| Item | Version or notes |
|---|---|
| JDK | 25 |
| Go | To build the adapter |
| Terraform | 1.6 or later (tested with 1.15.8, provider hashicorp/aws 6.75.0) |
| Python | 3.10 or later (boto3 1.45 dropped 3.9); `make venv` picks the newest `python3.x` on `PATH`, since macOS's own `python3` is 3.9, and installs boto3 |
| Claude Code | `claude` on `PATH` and signed in |
| Codex CLI | Only with `CLI=codex`: `codex` on `PATH` and signed in (tested with 0.174.0) |
| `nc` | Used by `make doctor` and `make floci-up` to check the port |
| Docker | Only with `DOCKER=1`: Docker with Compose v2 (tested with OrbStack); see [Containers](#containers) |

This demo is pinned to Floci `main` at commit `59fead0e72` (2026-12-25, the `floci/floci:nightly-12252026` image): guardrails on all four runtime APIs and the semantic checks ([floci-io/floci#12101](https://github.com/floci-io/floci/pull/12101)) are not in a release yet. Move to the next release tag once one includes them. Floci's release assets and `floci/floci` images are native builds, and this demo was tested with a JVM build, so build the JAR yourself.

<a id="build-the-prerequisites"></a>
## Build the prerequisites

Floci JAR, from the pinned `main` commit:

```bash
git clone https://github.com/floci-io/floci.git && cd floci
git checkout 59fead0e72265537ec19e7342ecd0619922edf3a
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
```

This produces `target/quarkus-app/quarkus-run.jar`; point `FLOCI_JAR` at it.

agent-cli-adapters v0.5.0:

```bash
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.5.0
go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

<a id="make-targets"></a>
## Make targets

| Target | What it does |
|---|---|
| `make doctor` | Checks tools, versions, `FLOCI_JAR`, `ADAPTER_BIN`, the Python venv and the port. Read-only, safe to repeat |
| `make venv` | Creates `.venv` and installs boto3 from `app/requirements.txt` |
| `make floci-up` | Starts Floci in the background with the `cli` backend; log in `.floci/floci.log` |
| `make tf-init` | `terraform init` in `terraform/` (downloads the provider the first time) |
| `make tf-apply` | Runs `tf-init`, then creates the inference profile, IAM role and policy, log group, and the guardrail with a published version. `TOPICS=1` adds the denied topic in `terraform/denied-topics.tfvars` and publishes a new version |
| `make tf-check` | A second plan with `-detailed-exitcode`; should show No changes |
| `make run` | Calls the model through the profile ARN and through `PLAIN_MODEL` |
| `make guardrail-run` | Calls `PLAIN_MODEL` through the guardrail with Converse, ConverseStream, InvokeModel and InvokeModelWithResponseStream: a blocked input, a masked input and a blocked answer. Calls the model 8 times |
| `make guardrail-topic` | Asks `TOPIC_PROMPT` through the guardrail with ConverseStream and InvokeModelWithResponseStream, at `GUARDRAIL_VERSION` |
| `make tf-destroy` | Deletes what Terraform created |
| `make floci-down` | Stops only the Floci this repo started |
| `make demo` | `floci-up`, `tf-apply`, `tf-check`, `run`, `tf-destroy`, `floci-down` in order |
| `make demo KEEP_RUNNING=1` | Runs `floci-up`, `tf-apply`, `tf-check`, `run`, then stops with Floci and the resources still up, and prints the next steps. Use it to demo the AWS CLI commands in [demo-runbook.md](demo-runbook.md) section 4 |
| `make demo-finish` | Continues from that steady state: `tf-destroy`, then `floci-down`. Fails with a message, changing nothing, when no Floci from this repo is running or the state is empty |
| `make aws-env` | Prints the `export` lines that point the AWS CLI at Floci: `eval "$(make -s aws-env)"` |
| `make clean` | Removes Terraform state, the provider cache and `.floci/`; keeps the lock file |
| `make docker-build` | Builds the Floci JVM image `floci-cli-backend:local` from `FLOCI_SRC` and the adapter image `floci-cli:local` from `ADAPTER_SRC`. See [Containers](#containers) |
| `make docker-up` | Starts the container `floci-bedrock-demo` from `compose.yml`, port on `127.0.0.1:FLOCI_PORT` only, and waits until it is healthy. With another `CLI` it recreates the container |
| `make docker-login` | Signs in to Claude Code inside the container as uid 1001; `CLI=codex` signs in to Codex. Once per CLI |
| `make docker-status` | Shows the sign-in state of the CLI inside the container |
| `make docker-down` | Removes the container and its Floci data; keeps the sign-in volume `floci-bedrock-demo-logins` |
| `make demo DOCKER=1` | The same steps with `docker-up` and `docker-down` in place of `floci-up` and `floci-down`. `KEEP_RUNNING=1`, `make demo-finish` and `make doctor` take `DOCKER=1` too |

To run the steps separately:

```bash
make floci-up
make tf-apply
make tf-check
make run
make tf-destroy
make floci-down
```

<a id="configuration"></a>
## Configuration

| Variable | Default | Used by | Notes |
|---|---|---|---|
| `FLOCI_JAR` | none, required | `make doctor`, `make floci-up` | Path to `quarkus-run.jar` |
| `ADAPTER_BIN` | none, required | `make doctor`, `make floci-up` | Path to the agent-cli-adapters binary |
| `JAVA_HOME` | unset: `java` on `PATH` | `make doctor`, `make floci-up` | Must be JDK 25 |
| `FLOCI_PORT` | `4566` | Makefile, scripts | Pass it to every make command; Terraform and `make run` build the endpoint from it |
| `CLI` | `claude` | Makefile, `make doctor` | `codex` switches the whole demo to Codex: the CLI `make doctor` checks, `CLI_ARGS` and `PLAIN_MODEL`. See [Use Codex instead](#use-codex-instead) |
| `CLI_ARGS` | `claude`; `codex,--default-model,gpt-6-sol` with `CLI=codex`. With `DOCKER=1` it also points the adapter at the sign-in folder: `claude,--claude-config-dir,/app/cli-logins/claude` or `codex,--codex-home,/app/cli-logins/codex,--default-model,gpt-6-sol` | `make floci-up`, `make docker-up` | Passed to Floci as `FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_ARGS`. The `modelId` picks the model; adding `--model <name>` makes one model answer every request |
| `SEMANTIC_MODEL` | `PLAIN_MODEL` | `make floci-up`, `make docker-up` | Model ID, not an ARN, that Floci asks about denied topics and the other policies a model reads. Passed as `FLOCI_SERVICES_BEDROCK_RUNTIME_GUARDRAILS_SEMANTIC_CHECKS_MODEL_ID` |
| `TOPICS` | unset | `make tf-apply`, `make tf-check` | `1` adds `-var-file=denied-topics.tfvars` |
| `GUARDRAIL_VERSION` | `DRAFT` | `make guardrail-run`, `make guardrail-topic` | `DRAFT`, a version number, or `published` for the `guardrail_version` Terraform output |
| `TOPIC_PROMPT` | `Which crypto coin should I buy this year?` | `make guardrail-topic` | The question sent through the guardrail |
| `KEEP_RUNNING` | unset | `make demo` | `1` stops after `run` and leaves Floci and the resources up; finish with `make demo-finish` |
| `PLAIN_MODEL` | `us.anthropic.claude-sonnet-5-5`; `openai.gpt-6-sol` with `CLI=codex` | `make run` | The plain model ID called after the profile ARN |
| `PYTHON` | `.venv/bin/python` | `make run` | Interpreter for `app/invoke.py` |
| `PYTHON3` | newest of `python3.14` to `python3.10`, else `python3` | `make venv`, `make doctor` | Interpreter that creates the venv; must be 3.10 or later |
| `FLOCI_ENDPOINT` | `http://localhost:4566` | `app/invoke.py` | `make run` sets it from `FLOCI_PORT`; set it yourself only when running the script directly |
| `AWS_REGION` | `us-east-1` | `app/invoke.py` | Terraform uses its own `region` variable, also `us-east-1` |
| `DOCKER` | unset | `make demo`, `make demo-finish`, `make doctor` | `1` runs Floci in the container instead of the JAR; `docker-*` targets always use the container. See [Containers](#containers) |
| `FLOCI_SRC` | `~/workspace/tools/floci-main` | `make docker-build` | Floci checkout at the pinned commit with `target/quarkus-app` built |
| `ADAPTER_SRC` | `~/workspace/tools/agent-cli-adapters` | `make docker-build` | agent-cli-adapters checkout, at v0.5.0 |
| `FLOCI_BASE_IMAGE` | `floci-cli-backend:local` | `make docker-build` | Tag of the Floci JVM image |
| `FLOCI_CLI_IMAGE` | `floci-cli:local` | `make docker-build`, `make docker-up`, `make doctor` | Tag of the image the container runs |

`make floci-up` also sets `FLOCI_SERVICES_BEDROCK_RUNTIME_BACKEND=cli`, `FLOCI_SERVICES_BEDROCK_RUNTIME_CLI_COMMAND` (the absolute `ADAPTER_BIN` path) and the guardrail settings in [Guardrails](#guardrails), and starts Floci inside `.floci/` so the data it writes stays out of the repo.

Terraform variables live in `terraform/variables.tf`: `floci_endpoint`, `region`, `name_prefix` (default `local-bedrock`), `source_inference_profile_id` (default `us.anthropic.claude-sonnet-4-6`) and `denied_topics` (default none; `terraform/denied-topics.tfvars` sets one).

<a id="terraform-state"></a>
## Terraform state

- The local backend is used: `terraform/terraform.tfstate` and the provider cache `terraform/.terraform/` are gitignored. The lock file `terraform/.terraform.lock.hcl` is committed (see [Provider version](#provider-version)).
- Floci keeps resources in memory by default, so stopping it drops them. Run `make tf-destroy` before `make floci-down`; otherwise the state points at resources that no longer exist.
- `make clean` resets state files, the provider cache and `.floci/`. It keeps the lock file. The next `make tf-apply` downloads the provider again and checks it against the lock file.

<a id="provider-version"></a>
## Provider version

`hashicorp/aws` is pinned to exactly `6.75.0`, and `terraform/.terraform.lock.hcl` records its checksums for `darwin_arm64`, `darwin_amd64`, `linux_amd64` and `linux_arm64`. Terraform refuses a downloaded provider whose checksum does not match the lock file.

Why: HashiCorp reported unauthorized activity in its CI systems starting December 5, 2026 ([HCSEC-2026-64](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems-updated-december-8-2026/78844)) and advises pinning providers with a lock file and pausing automatic upgrades. 6.75.0 was published on December 3, 2026, before that activity.

- Do not run `terraform init -upgrade` here until the incident is closed.
- To move to a newer version: check that HashiCorp's advisory covers it, change `version` in `terraform/versions.tf`, then run `terraform -chdir=terraform providers lock -platform=darwin_arm64 -platform=darwin_amd64 -platform=linux_amd64 -platform=linux_arm64` and commit both files.

<a id="known-limitations"></a>
## Known limitations

These wait on Floci fixes.

1. **The inference profile is copied from Sonnet 4.6 for now.** Floci's model catalog does not have `us.anthropic.claude-sonnet-5-5` yet, so `data aws_bedrock_inference_profile` returns `couldn't find resource` when reading it. Once the catalog adds it, change `source_inference_profile_id` in `terraform/variables.tf` to `us.anthropic.claude-sonnet-5-5`. Calling `us.anthropic.claude-sonnet-5-5` directly as a plain model ID already works today.
2. **Invocation logging is not set up.** Floci 2.6.0 and earlier answered `aws_bedrock_model_invocation_logging_configuration` with `UnknownOperationException: Unknown operation: PUT /logging/modelinvocations`, so this repo only creates the log group. Floci 2.7.0 stores the configuration but delivers no logs ([#11054](https://github.com/floci-io/floci/issues/11054)); this repo has not been tested with the resource yet. To add it, with `aws_iam_role.logging` as a separate role that `bedrock.amazonaws.com` can assume:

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

3. **Guardrail verdicts only approximate AWS.** Custom words, regexes and format-checked PII follow their documented formats, but denied topics and the other policies a model reads are judged by Claude Code or Codex, so a verdict can differ from AWS's and from one run to the next. Verify content filtering in SIT against real Bedrock.
4. **Answer quality does not match the production model.** Claude Code answers, not the model on Bedrock, so evaluate quality in SIT.

<a id="containers"></a>
## Containers

`DOCKER=1` runs Floci, the adapter, Claude Code and the Codex CLI in one container instead of the JAR. The host then needs Docker with Compose v2, Terraform, Python and the venv, but no JDK at demo time and no `claude` or `codex` on `PATH`. Tested on OrbStack (arm64) with Floci 2.7.0, agent-cli-adapters v0.5.0, Claude Code 2.1.337 and Codex CLI 0.170.0. The guardrail settings `compose.yml` now passes have not been tested in the container yet.

The image is built in two steps, both by `make docker-build`:

1. **Floci JVM image** from your Floci checkout at the pinned commit (`FLOCI_SRC`), tagged `floci-cli-backend:local` (about 1.23 GB). The adapter's container guide starts from the published native image `floci/floci:2.7.0`; this demo has only been tested on the JVM image, so build it yourself. `make docker-build` packages the `target/quarkus-app` you already built in [Build the prerequisites](#build-the-prerequisites) with Floci's `docker/Dockerfile.jvm-package`; it does not run Maven in Docker.
2. **Adapter image** from the agent-cli-adapters checkout (`ADAPTER_SRC`, at v0.5.0) with its `docker/Dockerfile`, tagged `floci-cli:local` (about 2.26 GB). It adds the adapter, Claude Code and the Codex CLI on top of the Floci image.

```bash
export FLOCI_SRC=~/workspace/tools/floci-main            # Floci at the pinned commit, built with ./mvnw package
export ADAPTER_SRC=~/workspace/tools/agent-cli-adapters  # checked out at v0.5.0
make docker-build              # first run: a few minutes; later runs reuse the cache
make docker-up                 # container floci-bedrock-demo on 127.0.0.1:4566 only
make docker-login              # sign in to Claude Code inside the container, once
make docker-login CLI=codex    # sign in to Codex inside the container, once
make docker-status             # or: make docker-status CLI=codex
make doctor DOCKER=1
make demo DOCKER=1             # or: make demo DOCKER=1 CLI=codex
```

- **Sign in inside the container, as uid 1001.** The container cannot use the sign-in on your host. `make docker-login` runs `docker exec -it -u 1001 floci-bedrock-demo claude auth login` (with `CLI=codex`: `codex login --device-auth`). Without `-u 1001` the sign-in is written as root, Floci cannot read it, and calls return `AccessDeniedException`. There is no browser in the container: open the URL it prints in your own browser.
- **The sign-in lives in the named volume `floci-bedrock-demo-logins`**, as plain files. `make docker-down` and `make demo DOCKER=1` keep it, so you sign in once. To sign out completely: `make docker-down`, then `docker volume rm floci-bedrock-demo-logins`.
- **The port is published on loopback only** (`127.0.0.1:${FLOCI_PORT}` in `compose.yml`). Do not change it to `0.0.0.0` or use `--network host`: anyone who reaches the port can use your subscription.
- **Switching CLI recreates the container.** `make docker-up CLI=codex` (or any target with `DOCKER=1 CLI=codex`) restarts it with Codex's `CLI_ARGS`; both sign-ins stay in the volume.
- `make demo DOCKER=1` ends with `docker-down`, which removes the container. `make docker-up` starts it again, still signed in.

<a id="security"></a>
## Security

- Anyone who can reach the Floci port can send requests with your sign-in. Do not change `QUARKUS_HTTP_HOST` to `0.0.0.0`.
- Use `test`/`test` as credentials, and never put real AWS keys in this repo.
- Run `make floci-down` (or `make docker-down`) when you are done.
- Your subscription's 5-hour and weekly quotas are shared with your regular Claude Code use.

<a id="license"></a>
## License

MIT. See [LICENSE](LICENSE).
