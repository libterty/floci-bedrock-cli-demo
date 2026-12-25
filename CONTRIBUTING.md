**English** | [繁體中文](CONTRIBUTING.zh-TW.md)

# Contributing

Thanks for helping. This repository is a small demo: Terraform and boto3 against a local [Floci](https://github.com/floci-io/floci) whose Bedrock Runtime `cli` backend hands requests to [agent-cli-adapters](https://github.com/maxkuo-gc/agent-cli-adapters). Keep changes small and keep the demo easy to follow.

## Where to report what

| Problem | Where |
|---|---|
| This repo's Terraform, scripts, `app/invoke.py`, Makefile or docs | An issue here |
| Floci itself (wrong API response, missing operation, startup error) | [floci-io/floci issues](https://github.com/floci-io/floci/issues) |
| agent-cli-adapters (request rejected, CLI not driven correctly) | [agent-cli-adapters issues](https://github.com/maxkuo-gc/agent-cli-adapters/issues) |
| A security problem | Do not open a public issue. Follow [SECURITY.md](SECURITY.md) |

Not sure which one it is? Open an issue here with the output of `make doctor` and the relevant part of `.floci/floci.log`, and we will move it.

## Before you start

- Open an issue first, even for a typo: every pull request must close one. For anything beyond a typo, agree on the scope there before you start.
- One topic per pull request. A fix and an unrelated docs change go in separate PRs.

## Set up

Follow [Requirements](README.md#requirements) and [Build the prerequisites](README.md#build-the-prerequisites) in the README, then:

```bash
make venv
make doctor
```

`make doctor` must end with `可以 demo` ("ready to demo").

## Making changes

- **Docs come in two languages.** `README.md` and `README.zh-TW.md`, `demo-runbook.md` and `demo-runbook.zh-TW.md`, `CONTRIBUTING.md` and `CONTRIBUTING.zh-TW.md`, `SECURITY.md` and `SECURITY.zh-TW.md`, `MAINTAINERS.md` and `MAINTAINERS.zh-TW.md` are kept in sync: same sections, same order, identical commands and code blocks. Update both in the same PR. The Chinese text uses Taiwan Traditional Chinese.
- **No secrets or personal data.** Use `test`/`test` as AWS keys and placeholders such as `<account>` and `<id>` in sample output. Never paste real account IDs, keys, tokens or sign-in files.
- **No em dash** (U+2014) in any file. Use a colon, comma or period.
- **Keep the demo honest.** If something only works with a workaround or after a Floci change, say so in the docs.
- **Floci binds to `127.0.0.1` only.** Do not change scripts or docs to publish its port on other interfaces: anyone who reaches it can send requests on your Claude Code sign-in.

## Checks before opening a pull request

```bash
shellcheck scripts/*.sh .github/ci/*.sh
python3 -m py_compile app/invoke.py
for f in examples/*.json; do jq empty "$f"; done
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false
terraform -chdir=terraform validate
git grep -n $'\xe2\x80\x94' || echo "no em dash"
```

If your change touches the demo flow (Makefile, scripts, Terraform or `app/invoke.py`), also run it end to end:

```bash
make demo
```

`make demo` calls the model 4 times on your own Claude Code subscription. Say in the PR what you ran and what you saw.

CI runs the checks above and a smoke test: it starts a Floci nightly image with the `cli` backend, guardrails on, and a fixed answer (`.github/ci/fake-cli.sh`) in place of a signed-in CLI, then runs `terraform apply`, a second `terraform plan` that must show no changes, `app/invoke.py`, the guardrail walkthrough of the runbook's section 5 (`.github/ci/check-guardrails.sh`) and `terraform destroy`. It does not test the answers of Claude Code or Codex, so `make demo` is still yours to run.

## Commits and pull requests

- [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`. English, imperative, no trailing period, for example `fix: stop Floci only after tf-destroy succeeds`.
- After a PR is open, push fixes as new commits. Do not force-push.
- Fill in the PR template: the issue it closes, what changed and why, how you verified it, and the checklist.
- **Every PR must close an issue.** Add `Closes #N` (or `Fixes #N`, `Resolves #N`) to the PR description, where `#N` is an issue in this repository. The `linked-issue` check fails until the description has one; editing the description re-runs it. The PR must target `main`. Issues linked only under Development in the PR sidebar do not count, and neither does a keyword inside code or a quote. Dependabot PRs are exempt.
- **Reviewers and assignees are set for you.** The code owners in `.github/CODEOWNERS` are requested as reviewers, and the PR author and every commit author are assigned. Fork PRs are skipped: their token is read-only.
- Pull requests are reviewed by Greptile. Reply to each review thread with the commit that fixes it, or the reason not to change it.
- **Qodo reviews after a code owner approves.** Qodo writes the PR summary when the PR opens; its code review starts only when a code owner approves the PR, or when a code owner adds the `qodo-review` label (for a PR the code owner opened, which they cannot approve): `gh pr edit <N> --add-label qodo-review`. The label is removed once Qodo is asked, so add it again after new commits. Qodo is asked once per commit. On a fork PR neither starts Qodo, because the fork's token cannot comment: a code owner comments `/qodo-review` on the PR instead.
- Open work in progress as a draft. Neither CI nor Greptile runs on a draft; both start when you mark it ready for review.

## Releases

Pushing a version tag that points at `main` creates the GitHub Release, with notes generated from the merged pull requests:

```bash
git tag v1.2.0 origin/main
git push origin v1.2.0
```

A version with a `-`, such as `v1.3.0-rc.1`, is published as a prerelease.

## Conduct

This project follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
