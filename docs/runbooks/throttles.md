# Throttles

**Means:** AWS refused to start a function because too many were running. People saw errors, or jobs waited. It counts every function in the region.

1. On the dashboard, look at **Copies running at once** and **Function errors and throttles**. Is it the API or the worker?
2. **The worker:** harmless if short. The jobs wait in the queue and run later.
3. **The API:** open **Service Quotas**, **AWS Lambda**, **Concurrent executions**. If the limit is 10, request 1,000. It is free and usually takes a day or two.
4. Is the traffic real? In **Logs Insights**, run `filter msg = "request" | stats count(*) as n by ip | sort n desc`. One address with most of the requests is probably a robot.
5. If `api_reserved_concurrency` is set in Terraform, the cap may simply be too low.
