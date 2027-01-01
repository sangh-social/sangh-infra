# Dead-letter queue

**Means:** a background job failed all 5 tries, over about 40 minutes. It now waits for you, for 14 days. The alarm stays on until the queue is empty.

1. **Logs Insights**, saved query **job-problems**. The line `job failed its last try` or `daily sweep failed its last try` has the cause in `err`.
2. No such line? The worker could not start. Open the log group `/aws/lambda/sangh-staging-worker` and look for `settings:`, which lists what is wrong.
3. Fix the cause and deploy it. Do not send the jobs back before that, or they fail again.
4. Send them back: **SQS**, `sangh-staging-jobs-dead`, **Start DLQ redrive**, **Redrive to source queue**. This is safe: a job that was done in the end is skipped.
5. Not worth repeating, such as an old daily sweep? **Purge** the queue instead. That cannot be undone.
