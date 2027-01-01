# Let GitHub plan and apply

Both workflows exist but do nothing until a repository variable is set. Plans are useful early; switch on applies only once you trust them.

This repository is public, so its logs and comments are too. The workflows print only which resources change, such as ``update `module.sangh.aws_sqs_queue.jobs` ``. When something fails they say so without the reason: run `make plan` on your computer to see it.

## Plans on pull requests

On GitHub: **Settings**, **Secrets and variables**, **Actions**.

1. Under **Secrets**, add `AWS_ACCOUNT_ID`, `DOMAIN` and `ALERT_EMAIL`. They are secrets and not variables so that GitHub hides them in logs.
2. Under **Variables**, add `PLAN_ENABLED` with the value `true`.

The role it uses can read our settings but no secrets, logs or other buckets. Pull requests from forks get neither these secrets nor an AWS sign-in.

## Applies after a merge

This gives GitHub full control over the AWS account. Terraform needs that, because it creates permissions. The approval below is what protects you, so do not skip it.

1. **Settings**, **Environments**, **New environment**, named `staging`.
   - **Required reviewers:** yourself.
   - **Deployment branches:** only `main`.
2. **Settings**, **Rules**: protect `main`, so that it changes only through pull requests with `check` passing.
3. Create the role: set `ci_apply_enabled` to `true` by default in `bootstrap/variables.tf`, merge that, and run `make bootstrap`.
4. Add the variable `APPLY_ENABLED` with the value `true`.

From then on, a merge waits under **Actions** until you approve it, then applies `global` and `staging`. Read the plan in the pull request before you approve: a delete or a replace is in bold.

To stop it, delete the variable.
