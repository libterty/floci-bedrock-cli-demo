[English](CONTRIBUTING.md) | **繁體中文**

# 貢獻指南

感謝你願意幫忙。這個 repo 是一個小型 demo：用 Terraform 和 boto3 打本機的 [Floci](https://github.com/floci-io/floci)，Floci 的 Bedrock Runtime `cli` backend 再把請求交給 [agent-cli-adapters](https://github.com/maxkuo-gc/agent-cli-adapters)。修改請保持精簡，讓 demo 容易看懂。

## 問題要回報到哪裡

| 問題 | 回報到 |
|---|---|
| 這個 repo 的 Terraform、scripts、`app/invoke.py`、Makefile 或文件 | 這裡開 issue |
| Floci 本身（API 回應不對、缺少操作、啟動失敗） | [floci-io/floci 的 issues](https://github.com/floci-io/floci/issues) |
| agent-cli-adapters（請求被拒、沒有正確驅動 CLI） | [agent-cli-adapters 的 issues](https://github.com/maxkuo-gc/agent-cli-adapters/issues) |
| 資安問題 | 不要開公開的 issue，照 [SECURITY.zh-TW.md](SECURITY.zh-TW.md) 回報 |

不確定是哪一邊的問題？在這裡開 issue，附上 `make doctor` 的輸出和 `.floci/floci.log` 的相關段落，我們會幫忙轉過去。

## 動手之前

- 就算只是錯字，也要先開 issue：每個 PR 都必須關閉一個 issue。錯字以外的修改，先在 issue 裡談好範圍再動手。
- 一個 PR 只做一件事。修 bug 和不相關的文件修改要分成兩個 PR。

## 環境準備

照 README 的 [Requirements](README.zh-TW.md#requirements) 和 [Build the prerequisites](README.zh-TW.md#build-the-prerequisites) 準備好，再執行：

```bash
make venv
make doctor
```

`make doctor` 最後一行要是「可以 demo」。

## 修改時的規則

- **文件有兩種語言。** `README.md` 和 `README.zh-TW.md`、`demo-runbook.md` 和 `demo-runbook.zh-TW.md`、`CONTRIBUTING.md` 和 `CONTRIBUTING.zh-TW.md`、`SECURITY.md` 和 `SECURITY.zh-TW.md`、`MAINTAINERS.md` 和 `MAINTAINERS.zh-TW.md` 要保持同步：章節相同、順序相同、指令和程式碼區塊一字不差。兩份要在同一個 PR 裡一起改。中文用台灣繁體中文。
- **不放機密或個人資料。** AWS 金鑰一律用 `test`／`test`，範例輸出用 `<account>`、`<id>` 這類佔位字。不要貼真的帳號 ID、金鑰、token 或登入檔。
- **不用 em dash**（U+2014），任何檔案都一樣。改用冒號、逗號或句號。
- **demo 要照實寫。** 如果某個功能要繞路才能用，或要等 Floci 修正，文件裡要寫清楚。
- **Floci 只綁 `127.0.0.1`。** 不要把 scripts 或文件改成對其他網路介面開放 port：連得到的人都能用你的 Claude Code 登入送請求。

## 開 PR 前的檢查

```bash
shellcheck scripts/*.sh .github/ci/*.sh
python3 -m py_compile app/invoke.py
for f in examples/*.json; do jq empty "$f"; done
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false
terraform -chdir=terraform validate
git grep -n $'\xe2\x80\x94' || echo "no em dash"
```

如果改到 demo 流程（Makefile、scripts、Terraform 或 `app/invoke.py`），還要從頭跑一次：

```bash
make demo
```

`make demo` 會用你自己的 Claude Code 訂閱呼叫模型 4 次。請在 PR 裡寫你跑了什麼、看到什麼結果。

CI 會跑上面的檢查，再加一個冒煙測試：用 Floci 的 nightly 映像檔啟動 `cli` backend 並打開 guardrail，用固定的回答（`.github/ci/fake-cli.sh`）取代已登入的 CLI，接著跑 `terraform apply`、再跑一次 `terraform plan`（必須沒有變更）、`app/invoke.py`、runbook 第 5 節的 guardrail 流程（`.github/ci/check-guardrails.sh`），最後 `terraform destroy`。CI 不會測 Claude Code 或 Codex 實際的回答，所以 `make demo` 還是要自己跑。

## Commit 與 PR

- 照 [Conventional Commits](https://www.conventionalcommits.org/)：`feat:`、`fix:`、`docs:`、`refactor:`、`test:`、`chore:`。英文、祈使句、結尾不加句號，例如 `fix: stop Floci only after tf-destroy succeeds`。
- PR 開了之後，修正一律疊新的 commit，不要 force push。
- 照 PR 範本填寫：要關閉的 issue、改了什麼與為什麼改、怎麼驗證，以及檢查清單。
- **每個 PR 都必須關閉一個 issue。** 在 PR 描述加上 `Closes #N`（或 `Fixes #N`、`Resolves #N`），`#N` 是這個 repo 的 issue。描述裡沒有這一行，`linked-issue` 檢查就會失敗；改完描述會自動重跑。PR 必須以 `main` 為目標。只在 PR 側欄 Development 連結的 issue 不算，寫在程式碼區塊或引用裡的關鍵字也不算。Dependabot 的 PR 不受這條限制。
- **Reviewer 與 assignee 會自動設定。** `.github/CODEOWNERS` 列出的 code owner 會被指定為 reviewer，PR 作者和每個 commit 的作者會被設為 assignee。從 fork 開的 PR 會略過，因為它的 token 是唯讀的。
- PR 會由 Greptile 自動 review。每一則 review 都要回覆：附上修正的 commit，或說明為什麼不改。
- **Qodo 在 code owner 核准後才 review。** PR 開啟時 Qodo 只寫 PR 摘要；code owner 核准 PR，或 code owner 加上 `qodo-review` 標籤（用在 code owner 自己開的 PR，因為自己不能核准）之後，才會開始 code review：`gh pr edit <N> --add-label qodo-review`。請 Qodo review 之後標籤會自動移除，有新 commit 時再加一次即可。每個 commit 只會請一次。從 fork 開的 PR，核准和標籤都啟動不了 Qodo，因為 fork 的 token 不能留言：改由 code owner 在 PR 留言 `/qodo-review`。
- 還在進行中的工作請開成 draft。draft 不會跑 CI，Greptile 也不會 review；標成 ready for review 之後兩者才開始。

## 發版

push 一個指向 `main` 的版本 tag，就會建立 GitHub Release，release notes 從合併的 PR 自動產生：

```bash
git tag v1.2.0 origin/main
git push origin v1.2.0
```

版本號含 `-` 的，例如 `v1.3.0-rc.1`，會發成 prerelease。

## 行為準則

這個專案遵循[行為準則](CODE_OF_CONDUCT.md)。

## 授權

你提交的貢獻，同意以 [MIT License](LICENSE) 授權。
