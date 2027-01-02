# Throttles

**Means:** AWS refused to start a function because too many were running. People saw errors, or jobs waited. It counts every function in the region.

1. On the dashboard, look at **Copies running at once** and **Function errors and throttles**. Is it the API or the worker?
2. **The worker:** harmless if short. The jobs wait in the queue and run later.
3. **The API:** open **Service Quotas**, **AWS Lambda**, **Concurrent executions**. If it says 10, the API and the worker share those 10. You can request 1,000; it is free and usually takes a day or two. **Set `api_reserved_concurrency = 10` in `envs/staging/main.tf` and apply as soon as it is granted,** because the low quota was the only limit on cost.
4. Is the traffic real? In **Logs Insights**, run `filter msg = "request" | stats count(*) as n by ip | sort n desc`. One address with most of the requests is probably a robot.
5. Staging allows at most 10 copies of the API: through the account quota while that is 10, and through `api_reserved_concurrency` in `envs/staging/main.tf` after that. That protects you from a large bill. Raise it only for traffic that you know is real.
