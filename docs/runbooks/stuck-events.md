# Stuck events

**Means:** something was saved, but the jobs that follow from it did not start. Nothing is lost: the daily sweep at 03:00 sends them again.

Look in **Logs Insights**, saved query **errors-grouped**, for the last day:

- **`event not queued; the daily sweep will resend it`**: the program could not reach SQS at that moment. Once is harmless. Many at a time: check the [AWS status page](https://health.aws.amazon.com/health/status) for SQS in Singapore, and whether the functions' permissions or `QUEUE_URL` changed.
- **No such line, and the alarm came just after 03:00**: the sweep found undelivered events and sent them again. Its log line `daily sweep` says how many, in `events_resent`. Look for errors in the worker on the day before.

If the number grows every day, the worker is not finishing its jobs: see [dead-letter-queue](dead-letter-queue.md).
