# Run `make` to list the commands. CI runs `make check`, the same as you do.

TERRAFORM_VERSION  := 1.17.3
TFLINT_VERSION     := v0.66.0
GITLEAKS_VERSION   := v8.30.1
SHELLCHECK_VERSION := v0.11.0
NODE_VERSION       := 24-alpine
LEFTHOOK_VERSION   := v2.3.3
export AWS_CLI_VERSION := 2.44.11
export CRANE_VERSION   := v0.22.1

export AWS_REGION := ap-southeast-1

# You sign in through the profile that `make login` uses. GitHub Actions brings its own
# short-lived keys, and a profile would win over them.
ifndef AWS_ACCESS_KEY_ID
export AWS_PROFILE ?= sangh
endif

# Everything runs in Docker as your user, so nothing is installed and no file ends up
# owned by root.
CACHE      := $(CURDIR)/.cache
DOCKER_RUN := docker run --rm --user $(shell id -u):$(shell id -g) -v $(CURDIR):/src -w /src

# For checks: no AWS sign-in, and a separate working folder, so they never touch the
# connection to the real state.
TF_CHECK = $(DOCKER_RUN) -e TF_PLUGIN_CACHE_DIR=/src/.cache/plugins \
           -e TF_DATA_DIR=/src/.cache/check/$(1) hashicorp/terraform:$(TERRAFORM_VERSION) -chdir=$(1)

# For plan and apply: with your sign-in. Values set in the environment win over none,
# which is how GitHub passes the settings that you keep in terraform.tfvars.
TF_AWS = $(DOCKER_RUN) $(if $(shell test -t 0 && echo yes),-it) \
         -v $(HOME)/.aws:/home/tf/.aws -e HOME=/home/tf -e TF_PLUGIN_CACHE_DIR=/src/.cache/plugins \
         -e AWS_PROFILE -e AWS_REGION -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_SESSION_TOKEN \
         -e TF_VAR_domain -e TF_VAR_alert_email -e TF_CLI_ARGS_apply \
         hashicorp/terraform:$(TERRAFORM_VERSION) -chdir=$(1)

TFLINT := $(DOCKER_RUN) -v $(CACHE)/tflint:/tflint -e HOME=/tflint -e TFLINT_PLUGIN_DIR=/tflint -e GITHUB_TOKEN \
          ghcr.io/terraform-linters/tflint:$(TFLINT_VERSION) --config=/src/.tflint.hcl

# The secret scan sees the repo at its real path, along with the shared git folder, so it
# also works in a git worktree. GIT_INDEX_FILE is the temporary index that `git commit -a`
# uses. Without these, gitleaks scans nothing and still passes.
GIT_COMMON := $(shell git rev-parse --path-format=absolute --git-common-dir)
GITLEAKS   := docker run --rm --user $(shell id -u):$(shell id -g) -v $(CURDIR):$(CURDIR) \
              -v $(GIT_COMMON):$(GIT_COMMON) -w $(CURDIR) $(if $(GIT_INDEX_FILE),-e GIT_INDEX_FILE) \
              ghcr.io/gitleaks/gitleaks:$(GITLEAKS_VERSION)

ROOTS := bootstrap global envs/staging

# STACK=global or STACK=staging picks the folder to plan or apply.
STACK_DIR = $(if $(filter global,$(STACK)),global,$(if $(filter staging,$(STACK)),envs/staging))

.DEFAULT_GOAL := help
.PHONY: help setup fmt fmt-check validate lint test test-edge test-scripts shellcheck secret-scan secret-scan-staged check lock \
        login logout whoami bootstrap plan apply output placeholder-image secrets secret restart rotate-origin-secret \
        end-rotation apple-sign-in stop unlock destroy need-stack need-env

help: ## List the commands
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-22s %s\n", $$1, $$2}'

setup: ## Install the git hooks (run once after cloning; needs Go)
	GOBIN=$(CURDIR)/bin go install github.com/evilmartians/lefthook/v2@$(LEFTHOOK_VERSION)
	./bin/lefthook install

# --- Checks: nothing here talks to AWS ---

fmt: ## Format the Terraform files
	$(DOCKER_RUN) hashicorp/terraform:$(TERRAFORM_VERSION) fmt -recursive

fmt-check: ## Check the formatting
	$(DOCKER_RUN) hashicorp/terraform:$(TERRAFORM_VERSION) fmt -recursive -check -diff

# The tests are left to `make test`: validate cannot give a module its second provider.
# Loops instead of one target per folder: two at once would damage the shared plugin cache.
validate: | $(CACHE) ## Check that the Terraform files are valid
	@set -e; $(foreach root,$(ROOTS),echo "validate $(root)"; \
	$(call TF_CHECK,$(root)) init -backend=false -input=false -lockfile=readonly >/dev/null; \
	$(call TF_CHECK,$(root)) validate -no-tests;)

test: validate ## Run the Terraform tests against a pretend AWS
	@set -e; $(foreach root,global envs/staging,$(call TF_CHECK,$(root)) test;)

test-edge: ## Test the function that runs in CloudFront
	$(DOCKER_RUN) node:$(NODE_VERSION) node --test modules/sangh/edge/viewer_request.test.mjs

test-scripts: ## Test the secrets script against a pretend AWS
	@python3 scripts/secrets_test.py

lint: | $(CACHE) ## Look for mistakes in the Terraform files
	$(TFLINT) --init
	$(TFLINT) --recursive

shellcheck: ## Look for mistakes in the scripts
	$(DOCKER_RUN) koalaman/shellcheck:$(SHELLCHECK_VERSION) scripts/*.sh

secret-scan: ## Scan the git history for secrets
	$(GITLEAKS) git --no-banner --redact

secret-scan-staged: ## Scan staged changes for secrets (used by the git hook)
	$(GITLEAKS) git --staged --no-banner --redact

check: ## Run everything CI runs
	@$(MAKE) --no-print-directory -j4 --output-sync=target fmt-check lint test test-edge test-scripts shellcheck secret-scan

# Every folder uses the same provider, so one big download is enough.
lock: | $(CACHE) ## Record provider checksums after changing a provider version
	$(call TF_CHECK,bootstrap) providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_arm64
	cp bootstrap/.terraform.lock.hcl global/
	cp bootstrap/.terraform.lock.hcl envs/staging/

# --- AWS: these use your sign-in. Start with docs/runbooks/setup ---

login: ## Sign in to AWS; lasts some hours
	@mkdir -p $(HOME)/.aws
	@scripts/aws.sh sso login --use-device-code

logout: ## Sign out of AWS
	@scripts/aws.sh sso logout

whoami: ## Show which AWS account and user you are signed in as
	@scripts/aws.sh sts get-caller-identity

bootstrap: | $(CACHE) ## Create the state bucket and the GitHub sign-in (once)
	$(call TF_AWS,bootstrap) init -input=false
	$(call TF_AWS,bootstrap) apply
	@printf 'bucket = "%s"\n' "$$($(call TF_AWS,bootstrap) output -raw state_bucket | tr -d '\r')" > backend.hcl
	@scripts/aws.sh s3 cp - "s3://$$(cut -d'"' -f2 backend.hcl)/bootstrap/terraform.tfstate" < bootstrap/terraform.tfstate
	@echo "Wrote backend.hcl, and copied bootstrap's state to the bucket."

plan: need-stack | $(CACHE) ## Show what would change: make plan STACK=global|staging
	$(call TF_AWS,$(STACK_DIR)) init -input=false -backend-config=/src/backend.hcl
	$(call TF_AWS,$(STACK_DIR)) plan

apply: need-stack | $(CACHE) ## Change AWS, after showing the plan and asking: make apply STACK=global|staging
	$(call TF_AWS,$(STACK_DIR)) init -input=false -backend-config=/src/backend.hcl
	$(call TF_AWS,$(STACK_DIR)) apply

output: need-stack ## Show addresses and names after an apply: make output STACK=global|staging
	@$(call TF_AWS,$(STACK_DIR)) output

placeholder-image: ## Push the stand-in image that the first apply needs (once)
	@scripts/placeholder-image.sh

secrets: need-env ## Create the missing secrets in SSM: make secrets ENV=staging
	@scripts/secrets.sh fill $(ENV)

secret: need-env ## Replace one secret: make secret ENV=staging NAME=DATABASE_URL
	@scripts/secrets.sh set $(ENV) "$(NAME)"

restart: need-env ## Make new settings and secrets live, with the same code: make restart ENV=staging
	@scripts/restart.sh $(ENV)

rotate-origin-secret: need-env ## Change the secret between CloudFront and the API; safe to run again
	@scripts/secrets.sh rotate-origin $(ENV)

end-rotation: need-env ## Stop accepting the old secret, 10 minutes after rotate-origin-secret
	@scripts/secrets.sh end-rotation $(ENV)

apple-sign-in: need-env ## Save the settings of Sign in with Apple: make apple-sign-in ENV=staging
	@scripts/secrets.sh apple $(ENV)

stop: need-env ## EMERGENCY: take an environment offline to stop its costs: make stop ENV=staging
	@scripts/stop.sh $(ENV)

unlock: need-stack ## Remove a lock left by an apply that crashed: make unlock STACK=staging ID=<lock id>
	$(call TF_AWS,$(STACK_DIR)) force-unlock "$(ID)"

destroy: need-stack ## DELETE everything in a folder, after asking. Read docs/runbooks/tear-down.md first
	$(call TF_AWS,$(STACK_DIR)) destroy


need-stack:
	@test -n "$(STACK_DIR)" || { echo "add STACK=global or STACK=staging"; exit 1; }

need-env:
	@case "$(ENV)" in staging) ;; *) echo "add ENV=staging"; exit 1 ;; esac

$(CACHE):
	@mkdir -p $(CACHE)/plugins $(CACHE)/tflint
