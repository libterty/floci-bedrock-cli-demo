**English** | [繁體中文](README.zh-TW.md)

# local-bedrock-floci: develop against Bedrock locally, without waiting for AWS permissions

Terraform creates a Bedrock application inference profile and IAM roles on a local Floci, then boto3 calls `InvokeModel` and `InvokeModelWithResponseStream`. The answers come from your own signed-in Claude Code, and nothing on the path touches AWS.

## Why

Calling a model during local development has two blockers today:

1. **New team members wait for an AWS role.** They need a role with Bedrock invoke permissions and a working aws-vault setup before the agent can run.
2. **Every local test spends real tokens.** Running evals and retrying prompt changes are all billed per token.

This repo's approach: Floci emulates Bedrock locally, and Bedrock Runtime uses the `cli` backend to hand requests to agent-cli-adapters, which gets the answer from Claude Code. The code changes only `endpoint_url`, and Terraform changes only the provider's `endpoints`.

## Architecture

```text
app/invoke.py (boto3)            terraform/ (hashicorp/aws ~> 6.0)
  endpoint_url=localhost:4566      endpoints { bedrock, iam, sts, logs }
          │                                   │
          ▼                                   ▼
        Floci  ── bedrock-runtime (backend=cli) ── bedrock control plane (inference profiles, model catalog)
          │
          ▼  stdin: Converse JSON, stdout: ConverseStream JSONL
  agent-cli-adapters v0.2.2 ──► claude (signed in with your own subscription)
```

Use `test`/`test` as the keys; Floci does not check them. By default Floci listens only on `127.0.0.1`.

## Requirements

| Item | Version or notes |
|---|---|
| JDK | 25 |
| Go | To build the adapter |
| Terraform | 1.6 or later (tested with 1.15.8, provider hashicorp/aws 6.75.0) |
| Python | 3.9 or later; `make venv` installs boto3 |
| Claude Code | `claude` on `PATH` and signed in |

The latest Floci release, 2.6.0, does not include the `cli` backend, so build the JAR from main.

## Steps

For the full live demo flow and troubleshooting, see [demo-runbook.md](demo-runbook.md).

### 1. Build Floci (from main)

```bash
git clone https://github.com/floci-io/floci.git && cd floci
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package   # produces target/quarkus-app/quarkus-run.jar
```

### 2. Build agent-cli-adapters

```bash
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.2.2
go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

### 3. Run the whole flow at once

```bash
export FLOCI_JAR=/path/to/floci/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=$HOME/bin/agent-cli-adapters
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home

make venv
make doctor        # checks tools, versions, FLOCI_JAR, ADAPTER_BIN and the port
make demo          # floci-up → tf-apply → tf-check → run → tf-destroy → floci-down
```

`make demo` calls the model 4 times (InvokeModel and streaming once each, for both the inference profile ARN and a plain model ID), using your Claude Code quota. If port 4566 is taken, add `FLOCI_PORT=4599`. `make doctor` and `make help` print their output in Traditional Chinese.

To run the steps separately:

```bash
make floci-up      # starts Floci in the background, log in .floci/floci.log
make tf-apply      # creates the inference profile, IAM role and policy, log group
make tf-check      # second plan, should show No changes
make run           # calls the model
make tf-destroy
make floci-down    # stops only the Floci this repo started
```

### Expected output (from a real run)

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

## What this repo demonstrates

| File | Contents | Status |
|---|---|---|
| `terraform/main.tf` | `aws_bedrock_inference_profile`, `data aws_bedrock_inference_profile` | Works: apply, second plan with no changes, destroy |
| `terraform/main.tf` | `aws_iam_role`, `aws_iam_policy` (with a `bedrock:InferenceProfileArn` condition), attachment | Works; by default Floci does not use it to check permissions |
| `terraform/main.tf` | `aws_cloudwatch_log_group` | Works |
| `app/invoke.py` | boto3 `invoke_model`, `invoke_model_with_response_stream`, Anthropic Messages body | Works |

Key boto3 settings:

```python
boto3.client("bedrock-runtime", endpoint_url="http://localhost:4566", region_name="us-east-1",
             aws_access_key_id="test", aws_secret_access_key="test",
             config=Config(read_timeout=330, retries={"total_max_attempts": 1}))
```

- `read_timeout` must be larger than Floci's `CLI_REQUEST_TIMEOUT_SECONDS` (default 300).
- `total_max_attempts=1` turns off retries; `max_attempts=1` still makes one extra attempt and spends quota twice.

## Known limitations (waiting on Floci fixes)

1. **With an inference profile ARN, Floci must start with `claude,--model,sonnet`.** Floci passes the profile ARN to the adapter unchanged, and adapter v0.2.2 does not recognize it as a Claude model, so it returns `ValidationException: Model ID arn:...:application-inference-profile/... is not a Claude model`. `scripts/start-floci.sh` passes `--model sonnet` by default, so every request is answered by Claude Code's sonnet, whatever the modelId.
2. **The inference profile is copied from Sonnet 4.6 for now.** Floci's model catalog does not have `us.anthropic.claude-sonnet-5-5` yet, so `data aws_bedrock_inference_profile` returns `couldn't find resource` when reading it. Once the catalog adds it, change `source_inference_profile_id` in `variables.tf` to `us.anthropic.claude-sonnet-5-5`. Calling `us.anthropic.claude-sonnet-5-5` directly as a plain model ID already works today.
3. **Invocation logging cannot be enabled.** On Floci, `aws_bedrock_model_invocation_logging_configuration` returns `UnknownOperationException: Unknown operation: PUT /logging/modelinvocations`, so this repo only creates the log group. Once Floci supports it, you can add:

   ```hcl
   # Not supported by Floci yet; adding this makes apply fail
   resource "aws_bedrock_model_invocation_logging_configuration" "this" {
     logging_config {
       text_data_delivery_enabled = true
       cloudwatch_config {
         log_group_name = aws_cloudwatch_log_group.invocations.name
         role_arn       = aws_iam_role.logging.arn # a separate role that bedrock.amazonaws.com can assume
       }
     }
   }
   ```

4. **The adapter rejects requests that include tools or guardrailConfig.** Locally you only verify that the path works; content filtering and the tool loop still need to be verified in SIT against real Bedrock.

## Can I run it in a container?

The official Floci image contains neither the adapter nor `claude`, so choosing the `cli` backend fails at startup. To use a container, build a new image from `docker/Dockerfile` in the agent-cli-adapters repo, with a Floci image that has the `cli` backend (for example `floci/floci:nightly`) as `FLOCI_IMAGE`, and sign in to Claude Code inside the container (sign-in data lives in the `/app/cli-logins` volume). Bind the port to loopback only: `-p 127.0.0.1:4566:4566`. This path has not been tested in this repo; start with the JAR.

## Security

- Anyone who can reach the Floci port can send requests with your sign-in. Do not change `QUARKUS_HTTP_HOST` to `0.0.0.0`.
- Run `make floci-down` when you are done.
- Your subscription's 5-hour and weekly quotas are shared with your regular Claude Code use.
