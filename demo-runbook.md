**English** | [繁體中文](demo-runbook.zh-TW.md)

# Demo Runbook: Floci Bedrock cli + agent-cli-adapters

A live demo of "create Bedrock resources with Terraform, change only the endpoint in the code, and call the model locally without waiting for AWS permissions." Use it together with the "Floci Bedrock cli local development" slides.

The whole demo takes about 5 minutes and calls the model 4 times, using your own Claude Code quota.

## 1. The day before: prepare the environment

### 1.1 Check that the tools are in place

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make doctor
```

`make doctor` checks Java 25, Terraform 1.6 or later, Python 3.9 or later, `claude`, `nc`, plus `FLOCI_JAR`, `ADAPTER_BIN`, the Python virtual environment, port 4566 and the Terraform provider. Each failure prints how to fix it. Its output is in Traditional Chinese: when everything passes, the last line starts with `可以 demo` ("ready to demo").

At this point Floci and the adapter are not built yet, so `FLOCI_JAR`, `ADAPTER_BIN` and the virtual environment will show FAIL. Finish 1.2 through 1.4 first, then run it again before the 1.5 rehearsal.

Claude Code's sign-in state cannot be checked automatically: run `claude` once by hand and confirm you do not need to sign in again.

### 1.2 Build the Floci JAR (from main)

Release 2.6.0 does not have the `cli` backend yet, so build from main. Build it in a fixed location, not a temp directory, so it survives a reboot.

```bash
mkdir -p ~/workspace/tools && cd ~/workspace/tools
git clone https://github.com/floci-io/floci.git floci-main && cd floci-main
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export LC_ALL=C LANG=C MAVEN_OPTS="-Duser.language=en -Duser.country=US"
./mvnw -q -DskipTests -Dcheckstyle.skip package
ls target/quarkus-app/quarkus-run.jar
```

To update later: `git pull`, then rerun the `./mvnw` line.

### 1.3 Build agent-cli-adapters

```bash
cd ~/workspace/tools
git clone https://github.com/maxkuo-gc/agent-cli-adapters.git && cd agent-cli-adapters
git checkout v0.2.2
mkdir -p ~/bin && go build -o ~/bin/agent-cli-adapters ./cmd/agent-cli-adapters
```

### 1.4 Set up the Python environment (once)

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
make venv
```

### 1.5 Rehearse once

```bash
cd ~/workspace/me/floci-bedrock-cli-demo
export JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home
export FLOCI_JAR=~/workspace/tools/floci-main/target/quarkus-app/quarkus-run.jar
export ADAPTER_BIN=~/bin/agent-cli-adapters
make doctor        # the last line must start with 可以 demo
make demo
```

When it finishes you should see 4 model answers, and Floci stops on its own at the end. For errors, see section 5.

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

### Expected output (step 4)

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

The model's answers differ on every run; the same format means success.

### Optional extras to show

```bash
terraform -chdir=terraform output              # the profile ARN created by Terraform
tail -f .floci/floci.log                        # in another terminal, watch the requests Floci receives
```

## 4. Limitations to state up front

Answer honestly when asked. Do not let the audience think local equals production.

| Limitation | Reason | When it gets fixed |
|---|---|---|
| Whatever `modelId` you pass, Claude Code's sonnet answers | When called with a profile ARN, Floci passes the ARN to the adapter unchanged and the adapter cannot tell which model it is, so Floci always starts with `claude,--model,sonnet` | Floci [#11053](https://github.com/floci-io/floci/issues/11053) plus the matching adapter change |
| The inference profile is copied from Sonnet 4.6 | Floci's model catalog does not have Sonnet 5.x yet | Once the catalog adds it, change `source_inference_profile_id` in `terraform/variables.tf` |
| No invocation logging | Floci does not support `aws_bedrock_model_invocation_logging_configuration` yet | Floci [#11054](https://github.com/floci-io/floci/issues/11054) |
| Requests with tools are rejected; guardrails are not applied | adapter v0.2.2 does not support tools; Floci does not evaluate guardrails during inference | The tool loop and content filtering still need to be verified in SIT against real Bedrock |
| Answer quality does not match the production model | Claude Code answers, not the model on Bedrock | Locally you only verify that the flow works; quality evaluation happens in SIT |
| No Floci release has the `cli` backend yet | The feature is merged into main but not released | The next Floci release |

## 5. When things go wrong

| Symptom | Cause | Fix |
|---|---|---|
| `port 4566 is already in use` | Another Floci or LocalStack is running | Add `FLOCI_PORT=4599` to every make command, or stop the other one first |
| `Floci JAR not found` | `FLOCI_JAR` path is wrong, or the JAR is not built yet | Go back to 1.2 |
| `adapter not executable` | `ADAPTER_BIN` path is wrong | Go back to 1.3 and confirm `~/bin/agent-cli-adapters` exists |
| `claude CLI not on PATH` | Not installed, or PATH not set | `which claude`; reopen the terminal if needed |
| `Floci exited during startup` | Usually JAVA_HOME is not 25 | Check `.floci/floci.log` and confirm `JAVA_HOME` |
| `make run` hangs for a long time | Claude Code is still answering, or the quota is used up | Wait up to 5 minutes; if the quota is used up, reschedule the demo |
| `ValidationException: ... is not a Claude model` | Floci was started without `--model sonnet` | Do not override `CLI_ARGS`; run `make floci-down`, then `make floci-up` |
| `ThrottlingException` | Claude Code quota hit its limit | Wait for the quota to recover; do not use it up before the demo |
| `tf-check` shows changes | Floci version differs from the rehearsal | Rebuild the JAR and rehearse again, or skip this step |
| Terraform hangs on init | The first run has to download the provider | Run it once during rehearsal so it is cached |

To start over after a failure midway:

```bash
make tf-destroy    # fine even if it fails
make floci-down
make clean         # removes Terraform state and .floci/
```

## 6. After the demo

```bash
make floci-down
make clean
```

Confirm nothing is left running:

```bash
nc -z 127.0.0.1 4566 && echo "還有服務在 4566" || echo "已清乾淨"
```

## 7. Security reminders

- Floci listens only on `127.0.0.1`. Do not change `QUARKUS_HTTP_HOST` to `0.0.0.0`, or anyone who can reach this port can send requests with your Claude Code sign-in.
- Always use `test`/`test` as credentials, and never put real AWS keys in this repo.
- While presenting, do not open `~/.claude` or any window with sign-in data.
