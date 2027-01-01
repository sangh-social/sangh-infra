# API errors

**Means:** over 1% of requests failed on our side (a 5xx) within 5 minutes. With little traffic, one failed request is enough.

1. **Logs Insights**, saved query **errors-grouped**, last hour. It shows which error happens most, and in which `version`.
2. Did it start with a deploy? Then roll back: move the `live` alias to the previous version (the backend's `make rollback`), and look for the cause after.
3. Is the error `service_unavailable`? The database cannot be reached. Look at [Neon's status](https://neonstatus.com), and in Neon's console whether the 100 free CU-hours are used up.
4. No error in the logs, but the dashboard shows 5xx? The function stopped before it could write one. Open the log group `/aws/lambda/sangh-staging-api` and look for `settings:` (a wrong setting or secret) or `Task timed out`.
5. For one failed request, copy its `request_id` into the query **one-request**.
