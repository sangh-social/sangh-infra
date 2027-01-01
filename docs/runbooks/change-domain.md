# Change the domain

Do this before the store release, when Sangh gets a domain of its own. Installed apps know the API's address, so changing it later needs an app update.

AWS gets a new DNS zone, certificate and email identity, and loses the old ones. Staging is offline for up to an hour.

1. Put the new domain in `global/terraform.tfvars` and `envs/staging/terraform.tfvars`. A domain bought for Sangh can be used whole, such as `sangh.app`.
2. `make apply STACK=global`. The plan replaces the DNS zone; this time that is right. Then point the new domain at the new `name_servers` as in [step 3 of the setup](setup/3-global-and-dns.md), and wait for `dig`.
3. Check the new email domain as in [step 4](setup/4-email.md). If the account is out of the SES sandbox, it stays out.
4. `make apply STACK=staging`, then `make restart ENV=staging`, because the sender's address changed.
5. Change the GitHub secret `DOMAIN` if CI plans are on, and the address in the app's staging flavor.
6. Remove the old NS records where the old domain is managed. Do not skip this: an address that points at a deleted zone can be taken over by a stranger.
