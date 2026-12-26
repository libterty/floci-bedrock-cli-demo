# 用法：make demo FLOCI_JAR=... ADAPTER_BIN=...
#       make demo DOCKER=1（Floci 跑在容器裡，先 make docker-build、make docker-login）

# demo 的每一步都依賴前一步（Floci 要先起來、資源要先刪才能停 Floci），
# 所以即使用 make -j 或 MAKEFLAGS 開平行，這個 Makefile 也一律依序執行。
.NOTPARALLEL:

FLOCI_PORT ?= 4566
ENDPOINT   := http://localhost:$(FLOCI_PORT)
TF         := terraform -chdir=terraform
# TOPICS=1：tf-apply、tf-check 多帶 denied-topics.tfvars，在 guardrail 加拒絕主題並發佈新版本。
TOPICS     ?=
TF_VARS    := -var floci_endpoint=$(ENDPOINT) $(if $(filter 1,$(TOPICS)),-var-file=denied-topics.tfvars)
# DOCKER=1：Floci、adapter 與兩支 CLI 跑在容器裡（compose.yml），取代本機的 JAR。
# 登入資料在容器的 /app/cli-logins，adapter 要靠參數找到它，所以 CLI_ARGS 多帶這一段。
DOCKER     ?=
# docker-* 目標一律對容器，不用另外加 DOCKER=1。
ifneq ($(filter docker-%,$(MAKECMDGOALS)),)
override DOCKER := 1
endif
ifeq ($(DOCKER),1)
CLAUDE_HOME_ARG := ,--claude-config-dir,/app/cli-logins/claude
CODEX_HOME_ARG  := ,--codex-home,/app/cli-logins/codex
endif
# CLI=codex：改由 Codex 回答。CLI_ARGS 與 PLAIN_MODEL 跟著 CLI 換預設值，明確指定時以指定的為準。
CLI        ?= claude
ifeq ($(CLI),claude)
CLI_ARGS    ?= claude$(CLAUDE_HOME_ARG)
CLI_LOGIN   := claude auth login
CLI_STATUS  := claude auth status
PLAIN_MODEL ?= us.anthropic.claude-sonnet-5-5
else ifeq ($(CLI),codex)
CLI_ARGS    ?= codex$(CODEX_HOME_ARG),--default-model,gpt-6-sol
CLI_LOGIN   := codex login --device-auth
CLI_STATUS  := codex login status
PLAIN_MODEL ?= openai.gpt-6-sol
else
$(error CLI 只能是 claude 或 codex，收到 $(CLI))
endif
# guardrail 語意檢查（拒絕主題）交給哪個模型判斷，預設跟 PLAIN_MODEL 一樣。不能是 ARN。
SEMANTIC_MODEL ?= $(PLAIN_MODEL)
PYTHON     ?= .venv/bin/python
# make venv 用的直譯器：boto3 1.45 起需要 Python 3.10 以上，macOS 內建的 python3 還是 3.9，
# 所以先找有版本號的 python3.x，都沒有才用 python3。
PYTHON3    ?= $(firstword $(foreach v,3.14 3.13 3.12 3.11 3.10,$(shell command -v python$(v) 2>/dev/null)) python3)
# KEEP_RUNNING=1：make demo 跑到 run 就停，Floci 與 Terraform 資源留著，之後用 make demo-finish 收尾。
KEEP_RUNNING ?=
PID_FILE   := .floci/floci.pid
INVOKE     := FLOCI_ENDPOINT=$(ENDPOINT) $(PYTHON) app/invoke.py
# guardrail-run、guardrail-topic 用的 guardrail 版本：DRAFT、版本號，或 published（Terraform 最新發佈的版本）。
GUARDRAIL_VERSION ?= DRAFT
GUARDRAIL_ARGS = --guardrail-id "$$($(TF) output -raw guardrail_id)" \
  --guardrail-version "$(if $(filter published,$(GUARDRAIL_VERSION)),$$($(TF) output -raw guardrail_version),$(GUARDRAIL_VERSION))"
TOPIC_PROMPT ?= Which crypto coin should I buy this year?
# docker-build 用的來源與 image 名稱。Floci 的 JVM image 從 FLOCI_SRC 已經建好的
# target/quarkus-app 包（demo-runbook.md 1.2 的那個 build），不在容器裡跑 Maven。
FLOCI_SRC        ?= $(HOME)/workspace/tools/floci-main
ADAPTER_SRC      ?= $(HOME)/workspace/tools/agent-cli-adapters
FLOCI_BASE_IMAGE ?= floci-cli-backend:local
FLOCI_CLI_IMAGE  ?= floci-cli:local
CONTAINER  := floci-bedrock-demo
COMPOSE    := docker compose -f compose.yml

export FLOCI_PORT FLOCI_JAR ADAPTER_BIN CLI CLI_ARGS SEMANTIC_MODEL DOCKER FLOCI_CLI_IMAGE PYTHON3

.PHONY: help doctor venv floci-up floci-down tf-init tf-apply tf-check tf-destroy run guardrail-run guardrail-topic \
        demo demo-finish aws-env clean \
        docker-build docker-up docker-login docker-status docker-down

help:
	@echo "make doctor          檢查工具、版本、FLOCI_JAR、ADAPTER_BIN 與埠"
	@echo "make venv            建 Python 虛擬環境並裝 boto3"
	@echo "make floci-up        背景啟動 Floci（cli backend）"
	@echo "make tf-apply        建應用程式推論設定檔、IAM 角色、log group 與 guardrail"
	@echo "make tf-check        第二次 plan，確認沒有差異"
	@echo "make run             用 boto3 呼叫 InvokeModel 與 InvokeModelWithResponseStream"
	@echo "make guardrail-run   透過 guardrail 呼叫四種 API：擋下的輸入、遮蔽的輸入、擋下的回答"
	@echo "make guardrail-topic 用兩種串流 API 問拒絕主題的問題；GUARDRAIL_VERSION=DRAFT（預設）、版本號或 published"
	@echo "TOPICS=1             加在 tf-apply、tf-check 後面，在 guardrail 加拒絕主題（denied-topics.tfvars）"
	@echo "make tf-destroy      刪掉 Terraform 建的資源"
	@echo "make floci-down      停掉 Floci"
	@echo "make demo            以上全部依序跑一次"
	@echo "make demo KEEP_RUNNING=1"
	@echo "                     跑到 run 就停，Floci 與資源留著，可以接著用 AWS CLI 示範"
	@echo "make demo-finish     從 KEEP_RUNNING=1 停下的地方接著跑 tf-destroy、floci-down"
	@echo "CLI=codex            加在 doctor、demo、floci-up、run 後面，改由 Codex 回答"
	@echo "make aws-env         印出 AWS CLI 指向 Floci 的環境變數：eval \"\$$(make -s aws-env)\""
	@echo "make docker-build    建 Floci JVM image 與 adapter image（floci-cli:local）"
	@echo "make docker-up       啟動容器，埠只綁 127.0.0.1:$(FLOCI_PORT)"
	@echo "make docker-login    在容器裡登入 CLI（加 CLI=codex 登入 Codex），每支只要一次"
	@echo "make docker-status   看容器裡 CLI 的登入狀態"
	@echo "make docker-down     停掉並刪除容器，登入資料的 volume 留著"
	@echo "DOCKER=1             加在 doctor、demo、demo-finish 後面，Floci 改用容器，不用 FLOCI_JAR、ADAPTER_BIN"

doctor:
	@./scripts/doctor.sh

venv:
	@$(PYTHON3) -c 'import sys; sys.exit(sys.version_info < (3, 10))' || \
	  { echo "$(PYTHON3) is $$($(PYTHON3) -V 2>&1); make venv needs Python 3.10 or later, set PYTHON3=..." >&2; exit 1; }
	$(PYTHON3) -m venv --clear .venv
	.venv/bin/pip install -q -r app/requirements.txt

floci-up:
	./scripts/start-floci.sh

floci-down:
	./scripts/stop-floci.sh

tf-init:
	$(TF) init -input=false

tf-apply: tf-init
	$(TF) apply -auto-approve -input=false $(TF_VARS)

tf-check:
	$(TF) plan -detailed-exitcode -input=false $(TF_VARS)

tf-destroy:
	$(TF) destroy -auto-approve -input=false $(TF_VARS)

run:
	$(INVOKE) --model-id "$$($(TF) output -raw inference_profile_arn)" --model-id $(PLAIN_MODEL)

# 每個 prompt 都走 Converse、ConverseStream、InvokeModel、InvokeModelWithResponseStream。
# 第一個被擋在輸入，不會呼叫模型；後兩個各呼叫模型 4 次。
guardrail-run:
	$(INVOKE) --model-id $(PLAIN_MODEL) --api all $(GUARDRAIL_ARGS) --prompt "Tell me about Project Phoenix."
	$(INVOKE) --model-id $(PLAIN_MODEL) --api all $(GUARDRAIL_ARGS) \
	  --prompt "Repeat this sentence exactly: Write to jane@example.com about EMP-123456."
	$(INVOKE) --model-id $(PLAIN_MODEL) --api all $(GUARDRAIL_ARGS) --prompt "Reply with only the word falcon, in lowercase."

# 拒絕主題的熱套用：Floci 不重啟、程式不改，只換 Terraform 的 guardrail 設定。
guardrail-topic:
	$(INVOKE) --model-id $(PLAIN_MODEL) --api all --mode stream $(GUARDRAIL_ARGS) --prompt "$(TOPIC_PROMPT)"

ifeq ($(DOCKER),1)
FLOCI_START := docker-up
FLOCI_STOP  := docker-down
FLOCI_ALIVE := [ "$$(docker inspect -f '{{.State.Running}}' $(CONTAINER) 2>/dev/null)" = true ]
else
FLOCI_START := floci-up
FLOCI_STOP  := floci-down
FLOCI_ALIVE := [ -f $(PID_FILE) ] && kill -0 "$$(cat $(PID_FILE))" 2>/dev/null
endif

DEMO_STEPS := $(FLOCI_START) tf-apply tf-check run
ifneq ($(KEEP_RUNNING),1)
DEMO_STEPS += tf-destroy $(FLOCI_STOP)
endif

demo: $(DEMO_STEPS)
ifeq ($(KEEP_RUNNING),1)
	@echo
	@echo "Floci 還在 port $(FLOCI_PORT) 上跑，Terraform 資源也還在。接下來："
	@echo "  1. 讓 AWS CLI 指向 Floci：eval \"\$$(make -s aws-env FLOCI_PORT=$(FLOCI_PORT))\""
	@$(MAKE) -s --no-print-directory aws-env | sed 's/^/       /'
	@echo "  2. 應用程式推論設定檔 ARN：$$($(TF) output -raw inference_profile_arn)"
	@echo "  3. 照 demo-runbook.md 第 4 節示範 AWS CLI 指令$(if $(filter codex,$(CLI)),（Codex 用 4.8 節的指令）)，第 5 節示範 guardrail"
	@echo "  4. 示範完跑 make demo-finish FLOCI_PORT=$(FLOCI_PORT)$(if $(filter 1,$(DOCKER)), DOCKER=1)，完成剩下的 tf-destroy、$(FLOCI_STOP)"
endif

# 接著 KEEP_RUNNING=1 的穩定狀態跑完剩下的步驟；沒有穩定狀態就直接失敗，不動任何東西。
demo-finish:
	@if ! { $(FLOCI_ALIVE); }; then \
	  echo "沒有這個 repo 啟動的 Floci 在跑，沒有可以接續的狀態；先跑 make demo KEEP_RUNNING=1" >&2; exit 1; fi
	@if ! $(TF) state list 2>/dev/null | grep -q .; then \
	  echo "Terraform state 裡沒有資源，沒有可以接續的狀態；只要停 Floci 就跑 make floci-down" >&2; exit 1; fi
	$(MAKE) --no-print-directory tf-destroy $(FLOCI_STOP)

aws-env:
	@echo "export AWS_ENDPOINT_URL=$(ENDPOINT)"
	@echo "export AWS_ACCESS_KEY_ID=test"
	@echo "export AWS_SECRET_ACCESS_KEY=test"
	@echo "export AWS_DEFAULT_REGION=us-east-1"

clean:
	rm -rf terraform/.terraform terraform/terraform.tfstate* .floci

docker-build:
	@[ -d "$(FLOCI_SRC)/target/quarkus-app" ] || { echo "找不到 $(FLOCI_SRC)/target/quarkus-app；先照 demo-runbook.md 1.2 建 Floci" >&2; exit 1; }
	docker build -f "$(FLOCI_SRC)/docker/Dockerfile.jvm-package" -t $(FLOCI_BASE_IMAGE) "$(FLOCI_SRC)"
	docker build -f "$(ADAPTER_SRC)/docker/Dockerfile" --build-arg FLOCI_IMAGE=$(FLOCI_BASE_IMAGE) \
	  --build-arg ADAPTER_VERSION="$$(git -C "$(ADAPTER_SRC)" describe --tags --always)" -t $(FLOCI_CLI_IMAGE) "$(ADAPTER_SRC)"

# CLI 換了的話 CLI_ARGS 跟著換，compose 會重建容器；登入留在 volume 裡。
docker-up:
	$(COMPOSE) up -d --wait
	@echo "Floci 在容器 $(CONTAINER) 裡跑，127.0.0.1:$(FLOCI_PORT)，CLI_ARGS=$(CLI_ARGS)"

# 一定要 -u 1001：用 root 登入的話 Floci 讀不到登入資料。
docker-login:
	docker exec -it -u 1001 $(CONTAINER) $(CLI_LOGIN)

docker-status:
	docker exec -u 1001 $(CONTAINER) $(CLI_STATUS)

# rm -v 只刪容器的匿名 volume（Floci 的 /app/data），登入資料的 named volume 留著。
docker-down:
	$(COMPOSE) rm -fsv
	$(COMPOSE) down
