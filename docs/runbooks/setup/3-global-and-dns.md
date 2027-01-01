# 3. Shared parts and DNS

This creates the budget, the place where emails about alarms come from, the image registry, and a DNS zone for your subdomain. **From here it costs money:** the zone is $0.50 a month.

## Apply

1. Choose the subdomain that Sangh gets, such as `sangh.example.com`. The API will be `api.staging.sangh.example.com`.
2. Create your settings, and fill in the domain and your email address:

   ```sh
   cp global/terraform.tfvars.example global/terraform.tfvars
   ```

3. Apply. Read the plan, then type `yes`.

   ```sh
   make apply STACK=global
   ```

4. AWS sends an email named **AWS Notification - Subscription Confirmation**. Click its link, or no alarm will ever reach you.

## Give AWS the subdomain

Your domain stays where it is. You only tell it that AWS answers for the subdomain.

1. `make output STACK=global` prints four `name_servers`.
2. Where your domain's DNS is managed, add four records. Some sites take the full name, others only the part before your domain.

   | Type | Name | Value |
   | --- | --- | --- |
   | NS | `sangh` | the first name server |
   | NS | `sangh` | the second, and so on |

   If the site offers a proxy for records (Cloudflare's orange cloud), it does not apply to NS records. Add no other record with that name.
3. Wait, usually a few minutes, then check. It must print the same four names:

   ```sh
   dig +short NS sangh.example.com
   ```

**Do not go on to step 6 before this works.** AWS checks the certificate through this DNS, and the apply would wait for 20 minutes and then fail.

If your domain has CAA records, leave them: the subdomain gets its own, which allows Amazon.
