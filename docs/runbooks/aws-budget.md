# AWS budget

**Means:** AWS spending this month passed 80% or 100% of the budget ($2), or AWS expects it to pass 100%.

**A budget stops nothing, and it is late.** AWS updates these numbers a few times a day, so an email can come many hours after the spending began. The forecast also needs some weeks of history before it works. If the amount is rising fast, stop first and look for the cause after.

## Stop the costs now

```sh
make login
make stop ENV=staging
```

Staging goes offline. Nothing is deleted. The command sets the API to 0 copies, which works at once, and closes CloudFront, which takes a few minutes.

If the command fails, do the same in the console:

1. Region **Singapore**. **Lambda**, `sangh-staging-api`, **Configuration**, **Concurrency and recursion detection**, **Edit**, **Reserve concurrency**, `0`, **Save**.
2. **CloudFront**, tick the distribution `sangh-staging API`, **Disable**.

If the cost comes from background jobs, do step 1 for `sangh-staging-worker` too. Jobs then wait in the queue.

**To undo it:** `make apply STACK=staging`. The plan shows the API's concurrency and `enabled` going back. If you also stopped the worker, choose **Use unreserved account concurrency** for it in the console.

## Find the cause

1. Open **Billing and Cost Management**, **Cost Explorer**. Group by **Service**, this month, daily.
2. Compare with the table in the [README](../../README.md). Normal is about $0.60, nearly all Route 53.
3. What usually goes wrong:
   - **Lambda, CloudFront or CloudWatch:** a robot, or the app repeating a request without a pause. With the API limited to 10 copies, Lambda can cost about $8 a day at most. CloudFront and logs have no such limit.
   - **SQS:** two environments share one million free requests.
   - **Something we do not use:** an old project, or someone else in your account. If you do not recognise it, change your passwords, and follow AWS's [steps for a compromised account](https://repost.aws/knowledge-center/potential-account-compromise).

To remove everything for good, see [tear-down](tear-down.md). The amount is `monthly_budget_usd` in `global/`.
