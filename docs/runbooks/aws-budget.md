# AWS budget

**Means:** AWS spending this month passed 80% or 100% of the budget ($2). It is only a warning: AWS does not stop anything. The numbers are up to a day old.

1. Open **Billing and Cost Management**, **Cost Explorer**. Group by **Service**, this month, daily.
2. Compare with the table in the [README](../../README.md). Normal is about $0.60, nearly all Route 53.
3. What usually goes wrong:
   - **CloudWatch:** too many logs. Is the level `debug` with a lot of traffic?
   - **Lambda or CloudFront:** a robot, or the app repeating a request without a pause.
   - **SQS:** two environments share one million free requests.
   - **Something we do not use:** an old project, or someone else in your account. If you do not recognise it, change your passwords, and follow AWS's [steps for a compromised account](https://repost.aws/knowledge-center/potential-account-compromise).
4. To stop the cost at once: in **CloudFront**, disable the distribution. Staging is then offline.

The amount is `monthly_budget_usd` in `global/`.
