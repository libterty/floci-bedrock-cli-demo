# 用法：make demo FLOCI_JAR=... ADAPTER_BIN=...

# demo 的每一步都依賴前一步（Floci 要先起來、資源要先刪才能停 Floci），
# 所以即使用 make -j 或 MAKEFLAGS 開平行，這個 Makefile 也一律依序執行。
.NOTPARALLEL:

FLOCI_PORT ?= 4566
ENDPOINT   := http://localhost:$(FLOCI_PORT)
TF         := terraform -chdir=terraform
TF_VARS    := -var floci_endpoint=$(ENDPOINT)
# CLI=codex：改由 Codex 回答。CLI_ARGS 與 PLAIN_MODEL 跟著 CLI 換預設值，明確指定時以指定的為準。
CLI        ?= claude
ifeq ($(CLI),claude)
CLI_ARGS    ?= claude,--model,sonnet
PLAIN_MODEL ?= us.anthropic.claude-sonnet-5-5
else ifeq ($(CLI),codex)
CLI_ARGS    ?= codex,--model,gpt-6-sol
PLAIN_MODEL ?= openai.gpt-6-sol
else
$(error CLI 只能是 claude 或 codex，收到 $(CLI))
endif
PYTHON     ?= .venv/bin/python
# KEEP_RUNNING=1：make demo 跑到 run 就停，Floci 與 Terraform 資源留著，之後用 make demo-finish 收尾。
KEEP_RUNNING ?=
PID_FILE   := .floci/floci.pid

export FLOCI_PORT FLOCI_JAR ADAPTER_BIN CLI CLI_ARGS

.PHONY: help doctor venv floci-up floci-down tf-init tf-apply tf-check tf-destroy run demo demo-finish aws-env clean

help:
	@echo "make doctor          檢查工具、版本、FLOCI_JAR、ADAPTER_BIN 與埠"
	@echo "make venv            建 Python 虛擬環境並裝 boto3"
	@echo "make floci-up        背景啟動 Floci（cli backend）"
	@echo "make tf-apply        建應用程式推論設定檔、IAM 角色與 log group"
	@echo "make tf-check        第二次 plan，確認沒有差異"
	@echo "make run             用 boto3 呼叫 InvokeModel 與 InvokeModelWithResponseStream"
	@echo "make tf-destroy      刪掉 Terraform 建的資源"
	@echo "make floci-down      停掉 Floci"
	@echo "make demo            以上全部依序跑一次"
	@echo "make demo KEEP_RUNNING=1"
	@echo "                     跑到 run 就停，Floci 與資源留著，可以接著用 AWS CLI 示範"
	@echo "make demo-finish     從 KEEP_RUNNING=1 停下的地方接著跑 tf-destroy、floci-down"
	@echo "CLI=codex            加在 doctor、demo、floci-up、run 後面，改由 Codex 回答"
	@echo "make aws-env         印出 AWS CLI 指向 Floci 的環境變數：eval \"\$$(make -s aws-env)\""

doctor:
	@./scripts/doctor.sh

venv:
	python3 -m venv .venv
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
	FLOCI_ENDPOINT=$(ENDPOINT) $(PYTHON) app/invoke.py \
	  --model-id "$$($(TF) output -raw inference_profile_arn)" \
	  --model-id $(PLAIN_MODEL)

DEMO_STEPS := floci-up tf-apply tf-check run
ifneq ($(KEEP_RUNNING),1)
DEMO_STEPS += tf-destroy floci-down
endif

demo: $(DEMO_STEPS)
ifeq ($(KEEP_RUNNING),1)
	@echo
	@echo "Floci 還在 port $(FLOCI_PORT) 上跑，Terraform 資源也還在。接下來："
	@echo "  1. 讓 AWS CLI 指向 Floci：eval \"\$$(make -s aws-env FLOCI_PORT=$(FLOCI_PORT))\""
	@$(MAKE) -s --no-print-directory aws-env | sed 's/^/       /'
	@echo "  2. 應用程式推論設定檔 ARN：$$($(TF) output -raw inference_profile_arn)"
	@echo "  3. 照 demo-runbook.md 第 4 節示範 AWS CLI 指令$(if $(filter codex,$(CLI)),（Codex 用 4.7 節的指令）)"
	@echo "  4. 示範完跑 make demo-finish FLOCI_PORT=$(FLOCI_PORT)，完成剩下的 tf-destroy、floci-down"
endif

# 接著 KEEP_RUNNING=1 的穩定狀態跑完剩下的步驟；沒有穩定狀態就直接失敗，不動任何東西。
demo-finish:
	@if ! { [ -f $(PID_FILE) ] && kill -0 "$$(cat $(PID_FILE))" 2>/dev/null; }; then \
	  echo "沒有這個 repo 啟動的 Floci 在跑，沒有可以接續的狀態；先跑 make demo KEEP_RUNNING=1" >&2; exit 1; fi
	@if ! $(TF) state list 2>/dev/null | grep -q .; then \
	  echo "Terraform state 裡沒有資源，沒有可以接續的狀態；只要停 Floci 就跑 make floci-down" >&2; exit 1; fi
	$(MAKE) --no-print-directory tf-destroy floci-down

aws-env:
	@echo "export AWS_ENDPOINT_URL=$(ENDPOINT)"
	@echo "export AWS_ACCESS_KEY_ID=test"
	@echo "export AWS_SECRET_ACCESS_KEY=test"
	@echo "export AWS_DEFAULT_REGION=us-east-1"

clean:
	rm -rf terraform/.terraform terraform/.terraform.lock.hcl terraform/terraform.tfstate* .floci
