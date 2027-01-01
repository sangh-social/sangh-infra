# When setup fails

Terraform remembers what it has already created. After fixing the cause, run the same `make` command again.

## "Your account must be verified before you can add new CloudFront resources"

AWS does this to some accounts, and only AWS can lift it.

1. Open **Support Center**, **Create case**, **Account and billing**. This is free. Choose the service **Account** and the category closest to **Activation**.
2. Write: "Creating a CloudFront distribution fails with: Your account must be verified before you can add new CloudFront resources. Please verify my account."
3. Wait for the answer, usually a day or two, then run `make apply STACK=staging` again. What already exists costs nothing extra in the meantime.

## "Error acquiring the state lock"

Terraform locks the state so that two applies cannot run at once. If one was killed, its lock stays.

1. The message shows **Who** and **Created**. Make sure that no apply is running: not in another terminal, and not under **Actions** on GitHub. Removing the lock of a running apply can damage the state.
2. Copy the **ID** from the message:

   ```sh
   make unlock STACK=staging ID=<the id>
   ```

3. Run `make plan STACK=staging` and read what is left to do.

If the state itself is damaged, the bucket has older versions of it: **S3**, the bucket, `staging/terraform.tfstate`, **Versions**. Ask for help before you restore one.

## The certificate waits, then fails

AWS could not confirm the domain. In order:

1. `dig +short NS sangh.example.com` must print AWS's four name servers. If not, go back to [step 3](setup/3-global-and-dns.md).
2. `dig +short CAA sangh.example.com` must print `0 issue "amazon.com"`. A CAA record says who may issue certificates. Ours also replaces any rule of the parent domain, so you need not change anything there. If it prints something else, the parent domain's DNS still answers for the subdomain: fix step 1.
3. In the console, region **N. Virginia (us-east-1)**, **Certificate Manager** shows the reason. If it says **Failed**, delete that certificate there and apply again.

## "decreases account's UnreservedConcurrentExecution below its minimum value"

Your Lambda quota is below 110. Set `api_reserved_concurrency = -1` in `envs/staging/main.tf`. [Step 1](setup/1-aws-account.md) explains it.

## "EntityAlreadyExists", with `token.actions.githubusercontent.com`

The account already lets GitHub sign in, from an older project. If nothing uses it, delete it under **IAM**, **Identity providers**, and run `make bootstrap` again.

## "The source image ... does not exist"

Run `make placeholder-image`, then apply again.
