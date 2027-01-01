# Failed jobs

**Means:** a job was given up and nothing will try it again.

Run the saved query **job-problems** in **Logs Insights** and look at `msg`:

| `msg` | What happened | What to do |
| --- | --- | --- |
| `job failed for good` | The handler said that trying again cannot help | Read `err`. It is usually a bug |
| `job given up after 7 days` | The daily sweep sent it again for a week and it never worked | Find why in the earlier lines with the same `event_id` |
| `job not started in time on its last try` | The jobs before it in the batch took all the time. It is now in the dead-letter queue | Send it back, as in [dead-letter-queue](dead-letter-queue.md). If it repeats, a handler is too slow |
| `unreadable message dropped` | The queue held something the worker does not understand | Compare `version` before and after the last deploy. Did someone send a message by hand? |

Given-up jobs stay in the table `platform.outbox_deliveries`, with `failed_at` and `last_error`.
