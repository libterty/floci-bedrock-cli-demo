# 用法：make demo FLOCI_JAR=... ADAPTER_BIN=...
FLOCI_PORT ?= 4566
ENDPOINT   := http://localhost:$(FLOCI_PORT)
TF         := terraform -chdir=terraform
TF_VARS    := -var floci_endpoint=$(ENDPOINT)
PLAIN_MODEL ?= us.anthropic.claude-sonnet-5-5
PYTHON     ?= .venv/bin/python

export FLOCI_PORT FLOCI_JAR ADAPTER_BIN

.PHONY: help doctor venv floci-up floci-down tf-init tf-apply tf-check tf-destroy run demo clean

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

demo: floci-up tf-apply tf-check run tf-destroy floci-down

clean:
	rm -rf terraform/.terraform terraform/.terraform.lock.hcl terraform/terraform.tfstate* .floci
