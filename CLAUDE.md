# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Terraform for Sangh's AWS infrastructure. `docs/engineering-standards.md` in `monolith-backend` is binding, above all topics 15, 16, 18 and 19; its `docs/tasks.md` has notes for B12 about what the program needs. `README.md` describes the folders.

## Rules

- **Never run `make bootstrap`, `make apply`, `make destroy`, `make stop`, `make secrets` or any other command that changes AWS.** Suraj runs those. `make check` needs no AWS account.
- **The repository is public.** No account id, domain, email address or secret in code, docs, commits or CI output. Examples use `sangh.example.com` and `123456789012`.
- **Resource addresses are printed in CI.** Never use a private value, such as the domain, as a `for_each` key.
- **Secrets never pass through Terraform.** `scripts/secrets.sh` writes them to SSM, and the origin secret also to CloudFront's key value store. Do not add a data source or resource that reads a secret: its value would be in the state.
- **The program needs all of Apple's settings or none**, so all of them are in SSM and `make apple-sign-in` writes them together.
- **The origin secret in use is the one in CloudFront's store**, not the one in SSM. Keep `scripts/secrets_test.py` passing: it fails a rotation at every call and checks that requests still work.
- **The backend's pipeline owns the live image.** Terraform ignores `image_uri` and the `live` alias's version.
- **10 alarm metrics are free for the whole account**, and a metric math alarm counts once per metric it reads. 9 are used; the tenth is kept for the Neon alarm.
- Every alarm has a runbook, linked in its description. The log lines that alarms count are copied from the backend: check them there.
- Explain in a comment why a setting has its value. Prefer repeating a few lines to a clever abstraction.

## Commands

- `make check`: everything CI runs. It must pass before a commit.
- `make fmt`, `make validate`, `make lint`, `make test`, `make test-edge`, `make test-scripts`, `make shellcheck`
- `make lock`: after changing a provider version.

Tool versions at the top of the `Makefile` are updated by hand; Dependabot covers the providers and the GitHub Actions. `required_version` must match the Makefile's Terraform version.

## Git

- One `main` branch. Branch from it and squash-merge the pull request.
- Conventional Commits: `feat(staging): …`, `fix(global): …`.
- Merging applies nothing. `docs/runbooks/switch-on-ci.md` says how to change that.
