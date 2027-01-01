# 7. Secrets

Have the two database addresses from step 5 ready, then run:

```sh
make secrets ENV=staging
```

It creates what is missing and never changes what exists, so it is safe to run again.

| Secret | Comes from | Who reads it |
| --- | --- | --- |
| `JWT_KEY` | Created for you | The functions; signs sign-in tokens |
| `ORIGIN_SECRET` | Created for you, and copied to CloudFront | The functions and CloudFront |
| `INTERNAL_SECRET` | Created for you | The functions and the deploy pipeline |
| `REVIEW_ACCOUNT_CODE` | Created for you | The functions and the deploy pipeline |
| `DATABASE_URL` | You paste it | The functions |
| `MIGRATOR_DATABASE_URL` | You paste it | Only the deploy pipeline |

They are stored encrypted in AWS, under **Systems Manager**, then **Parameter Store**. They are never in this repository or in Terraform's state. The migrator's address is under `/sangh-deploy/staging/`, which the functions may not read.

Setup is done. Next, deploy the backend from `monolith-backend`.
