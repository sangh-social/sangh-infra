# API latency

**Means:** the slowest 5% of requests took over 1 second, for 15 minutes.

1. **Logs Insights**, saved query **slow-operations**. Is one operation slow, or all of them?
2. **All, with little traffic:** these are cold starts of Lambda and of Neon, which sleeps after 5 minutes. Up to a second each is normal. If it happens every day, check that the schedule `warm-up` is on, under **EventBridge Scheduler**.
3. **All, with normal traffic:** look at the compute graph in Neon's console. If it is at its limit, a query is too heavy, or the database is too small.
4. **One operation:** it probably lacks an index or makes too many queries. Run its SQL with `EXPLAIN ANALYZE` on a development database.
5. Did it start with a deploy? Roll back as in [api-errors](api-errors.md).
