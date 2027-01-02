# 6. First apply

This creates staging. Check two things first: step 3's `dig` prints AWS's name servers, and `api_reserved_concurrency` fits your Lambda quota from step 1.

1. Lambda cannot create a function without an image, and ours does not exist yet. This puts a stand-in in the registry:

   ```sh
   make placeholder-image
   ```

2. Create the settings, with the same domain as in step 3:

   ```sh
   cp envs/staging/terraform.tfvars.example envs/staging/terraform.tfvars
   ```

3. Apply. It takes 5 to 15 minutes, mostly for CloudFront.

   ```sh
   make apply STACK=staging
   ```

4. Look at the addresses it created:

   ```sh
   make output STACK=staging
   ```

If it stops halfway, fix the cause and run it again: Terraform continues where it stopped. Common errors are in [when setup fails](../when-setup-fails.md).

**Nothing answers yet.** The API's address gives an error until the secrets exist (step 7) and the real image is deployed. The warm-up and the daily sweep are off until then: after the first good deploy, remove `schedules_enabled = false` from `envs/staging/main.tf` and apply again.
