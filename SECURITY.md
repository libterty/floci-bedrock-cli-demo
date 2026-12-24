**English** | [繁體中文](SECURITY.zh-TW.md)

# Security policy

## Reporting a vulnerability

Do not report a vulnerability in a public issue, pull request, discussion or commit message. Use [GitHub private vulnerability reporting](https://github.com/libterty/floci-bedrock-cli-demo/security/advisories/new). Only you and the maintainers in [MAINTAINERS.md](MAINTAINERS.md) can see the report.

Include the `make` command you ran (with `DOCKER` and `CLI` if you set them), the output of `make doctor`, the Floci and agent-cli-adapters versions, steps to reproduce, and what an attacker could read, change or spend. Do not attach sign-in files, real AWS keys, tokens or internal paths.

## Security model

This repository runs a demo on your machine. These are the boundaries it keeps:

- **Floci listens on loopback only.** Floci binds `127.0.0.1` by default, and `compose.yml` publishes the container's port on `127.0.0.1` only. Anyone who reaches the port can send requests on your Claude Code or Codex sign-in and spend your subscription quota.
- **Nothing on the path touches AWS.** Terraform, boto3 and the AWS CLI use `test`/`test` as keys against Floci. Your prompts do leave the machine: the CLI sends them to its own provider, as a normal Claude Code or Codex session would.
- **Sign-ins are plain files.** Without Docker, Floci uses the sign-in on your host. With `DOCKER=1`, the sign-in lives in the named volume `floci-bedrock-demo-logins`. `make docker-down` keeps it; `docker volume rm floci-bedrock-demo-logins` removes it.
- **Dependencies are pinned.** `hashicorp/aws` is pinned to an exact version with checksums in `terraform/.terraform.lock.hcl`, CI pins the Floci image by version, and every workflow pins its actions by commit SHA.
- **CI holds no secrets.** The smoke test answers with `.github/ci/fake-cli.sh` instead of a signed-in CLI. Workflows default to a read-only token, and the ones that run on pull requests never check out or run code from the PR with a write token.

## Scope

In scope:

- A script, Makefile target, `compose.yml` or doc in this repository that exposes the Floci port beyond loopback, or leaks a sign-in, key or token.
- A workflow that gives pull request code a write token or a secret, or an action, image or provider pin that does not hold.
- Sample output or docs in this repository that contain real account IDs, keys or personal data.

Out of scope:

- Vulnerabilities in Floci, agent-cli-adapters, Claude Code, Codex, Terraform or the AWS provider. Report those upstream: [floci-io/floci](https://github.com/floci-io/floci), [agent-cli-adapters](https://github.com/maxkuo-gc/agent-cli-adapters) or the vendor.
- Running the demo with the port published on other interfaces after changing the scripts yourself.
