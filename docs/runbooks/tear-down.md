# Tear down

Deletes Sangh from AWS so that it costs nothing. **This cannot be undone.** Only a person does this, by hand: no workflow here can.

To stop the costs for a while, use `make stop ENV=staging` instead ([aws-budget](aws-budget.md)). Then only the DNS zone and the images cost money, about $0.60 a month.

Do the steps in this order. Each `make destroy` lists what it will delete and waits for `yes`.

1. **Staging.** This takes up to 15 minutes, because CloudFront has to close first.

   ```sh
   make login
   make destroy STACK=staging
   ```

2. **NS records.** Delete the four NS records where your domain is managed, **before** the next step. A subdomain that points at a deleted zone can be taken over by a stranger.
3. **Images.** AWS refuses to delete a registry that holds images. In the console, region **Singapore**: **Elastic Container Registry**, `sangh`, select all images, **Delete**.
4. **The shared parts.** This also deletes the budget, so no warning comes after it.

   ```sh
   make destroy STACK=global
   ```

5. **Secrets.** They are free, but useless now: **Systems Manager**, **Parameter Store**, delete everything under `/sangh/` and `/sangh-deploy/`.
6. **Neon.** In Neon's console, the project's **Settings**, **Delete project**. This deletes all data.
7. **Check.** In **Billing and Cost Management**, **Cost Explorer**, the daily cost must be zero after two days. Look again at the start of next month.

**What stays:** the state bucket and GitHub's sign-in, from `bootstrap/`. They cost less than a cent, and the bucket is the record of what existed. Terraform refuses to delete the bucket (`prevent_destroy`) on purpose. If you want it gone as well:

1. In the console, **S3**, the bucket `sangh-terraform-state-…`, **Empty**. This also removes old versions.
2. Then **Delete** the bucket.
3. In **IAM**, delete the role `sangh-infra-plan` (and `sangh-infra-apply`, if it exists) and the identity provider `token.actions.githubusercontent.com`.
4. Delete `backend.hcl` and `bootstrap/terraform.tfstate` on your computer.
