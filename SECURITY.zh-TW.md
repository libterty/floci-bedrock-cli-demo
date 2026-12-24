[English](SECURITY.md) | **繁體中文**

# 安全政策

## 回報弱點

不要用公開 issue、PR、Discussion 或 commit message 回報安全問題，請使用 [GitHub 私密弱點回報](https://github.com/libterty/floci-bedrock-cli-demo/security/advisories/new)。回報內容只有你和 [MAINTAINERS.zh-TW.md](MAINTAINERS.zh-TW.md) 列出的維護者看得到。

請附上你執行的 `make` 指令（有設 `DOCKER`、`CLI` 的話一起附上）、`make doctor` 的輸出、Floci 與 agent-cli-adapters 的版本、重現步驟，以及攻擊者能讀到、改到或花掉什麼。不要附上登入檔、真的 AWS 金鑰、token 或內部路徑。

## 安全模型

這個 repo 在你的電腦上跑 demo，守住這幾條邊界：

- **Floci 只聽 loopback。** Floci 預設綁 `127.0.0.1`，`compose.yml` 也只把容器的埠開在 `127.0.0.1`。連得到這個埠的人，都能用你的 Claude Code 或 Codex 登入送請求，花掉你的訂閱額度。
- **整條路徑都不碰 AWS。** Terraform、boto3 和 AWS CLI 對 Floci 一律用 `test`／`test` 當金鑰。不過 prompt 還是會離開你的電腦：CLI 會把它送到自己的服務商，跟平常用 Claude Code 或 Codex 一樣。
- **登入資料是明文檔案。** 不用 Docker 時，Floci 用主機上的登入；`DOCKER=1` 時，登入資料存在 named volume `floci-bedrock-demo-logins`。`make docker-down` 會保留它，`docker volume rm floci-bedrock-demo-logins` 才會刪掉。
- **相依套件都有固定版本。** `hashicorp/aws` 固定在單一版本，checksum 記在 `terraform/.terraform.lock.hcl`；CI 用固定版本的 Floci image；每個 workflow 的 action 都用 commit SHA 固定。
- **CI 不放任何機密。** 冒煙測試用 `.github/ci/fake-cli.sh` 回答，不用已登入的 CLI。Workflow 預設只拿唯讀 token，在 PR 上跑的 workflow 也不會在拿著寫入權限時 checkout 或執行 PR 的程式。

## 範圍

算在範圍內：

- 這個 repo 的 script、Makefile 目標、`compose.yml` 或文件，讓 Floci 的埠對 loopback 以外開放，或洩漏登入、金鑰或 token。
- Workflow 讓 PR 的程式拿到寫入 token 或機密，或 action、image、provider 的版本固定失效。
- 這個 repo 的範例輸出或文件含有真的帳號 ID、金鑰或個人資料。

不在範圍內：

- Floci、agent-cli-adapters、Claude Code、Codex、Terraform 或 AWS provider 本身的弱點，請回報給上游：[floci-io/floci](https://github.com/floci-io/floci)、[agent-cli-adapters](https://github.com/maxkuo-gc/agent-cli-adapters) 或原廠。
- 你自己改了 scripts，把埠開放到其他網路介面之後跑 demo。
