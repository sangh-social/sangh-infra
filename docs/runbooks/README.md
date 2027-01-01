# Runbooks

Short instructions for doing something on AWS, or for finding out what is wrong. They assume you are new to AWS.

## First setup, in this order

1. [AWS account](setup/1-aws-account.md): make it safe and create your own sign-in
2. [Bootstrap](setup/2-bootstrap.md): the state bucket and GitHub's sign-in
3. [Shared parts and DNS](setup/3-global-and-dns.md): budget, registry, and giving AWS the subdomain
4. [Email](setup/4-email.md): check the domain and a test address
5. [Neon](setup/5-neon.md): the database
6. [First apply](setup/6-first-apply.md): staging itself
7. [Secrets](setup/7-secrets.md): what the program needs to start

If a step stops with an error, see [when setup fails](when-setup-fails.md).

Then deploy the backend, from `monolith-backend` (task B12b).

## When an alarm fires

| Alarm | Runbook |
| --- | --- |
| `sangh-staging-api-errors` | [api-errors](api-errors.md) |
| `sangh-staging-api-latency` | [api-latency](api-latency.md) |
| `sangh-staging-dead-letter-queue` | [dead-letter-queue](dead-letter-queue.md) |
| `sangh-staging-failed-jobs` | [failed-jobs](failed-jobs.md) |
| `sangh-staging-stuck-events` | [stuck-events](stuck-events.md) |
| `sangh-throttles` | [throttles](throttles.md) |
| `sangh-ses-bounces`, `sangh-ses-complaints` | [ses-health](ses-health.md) |
| Budget email from AWS | [aws-budget](aws-budget.md) |

In the AWS console, choose the region **Singapore (ap-southeast-1)** at the top right. Most things are in **CloudWatch**: **Dashboards** has `sangh-staging`, and **Logs Insights** has our searches under **Saved queries**, in the folder `sangh-staging`.

## Other jobs

- **[Stop all costs now](aws-budget.md#stop-the-costs-now)**
- [Delete everything](tear-down.md)
- [Google and Apple sign-in](sign-in-providers.md)
- [Change a secret](rotate-secrets.md)
- [Change the domain](change-domain.md)
- [Let GitHub plan and apply](switch-on-ci.md)
