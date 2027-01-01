# Sangh infrastructure

Terraform for Sangh, a group-first social app: everything it uses on AWS. So far there is one environment, staging. Nothing here is applied automatically.

This repository is public. The AWS account id, the domain, email addresses and secrets never go in it.

## What is here

| Folder | What it creates | How often it is applied |
| --- | --- | --- |
| `bootstrap/` | The bucket for Terraform's state, and GitHub's sign-in to AWS | Once, by hand |
| `global/` | Things every environment shares: DNS zone, email domain, image registry, budget, alarm emails | Rarely |
| `modules/sangh/` | One whole environment: two Lambda functions, queue, schedules, CloudFront, permissions, alarms, dashboard | Never directly |
| `envs/staging/` | Calls that module with staging's settings | When staging changes |

```
phone ──▶ CloudFront ──▶ sangh-staging-api ──▶ Neon (Postgres)
          adds a secret          │
                                 ▼
                      queue ──▶ sangh-staging-worker
                        ▲  └──▶ dead-letter queue ──▶ alarm email
         daily sweep ───┘
```

## Start

You need Docker, Make, `jq`, `openssl` and Python 3. Terraform and the AWS CLI run in Docker.

```sh
make setup   # git hooks, once (needs Go)
make check   # everything CI runs; needs no AWS account
make         # list every command
```

To create staging for the first time, follow [the setup runbooks](docs/runbooks/README.md) in order.

To change something later: edit, `make check`, open a pull request, merge, then `make plan STACK=staging` and `make apply STACK=staging`. Read the plan before you type `yes`; look for **destroy** and **replace**.

A changed setting or secret works only after `make restart ENV=staging` or the next deploy, because both functions run a fixed version.

## What it costs

**A flood of requests is the real risk.** Anyone can call the API, so staging runs at most 10 copies of it: about $8 a day for Lambda in the worst case. CloudFront and logs have no such limit. The budget only sends emails, hours late. To stop everything at once: `make stop ENV=staging` ([runbook](docs/runbooks/aws-budget.md)).

About **$0.60 a month**, plus tax, at staging's traffic. Prices are for Singapore, from AWS's pricing pages on 1 January 2027. The account is too old for AWS's free credits, so only limits that never expire are counted.

| Resource | Estimate a month | Price |
| --- | --- | --- |
| Route 53 zone | $0.50 | [$0.50 per zone](https://aws.amazon.com/route53/pricing/), charged at once and then on the 1st; lookups are $0.40 per million |
| ECR image storage | up to $0.10 | [$0.10 per GB](https://aws.amazon.com/ecr/pricing/); the newest 20 images are kept |
| SES emails | under $0.01 | [$0.10 per 1,000](https://aws.amazon.com/ses/pricing/) |
| S3, for Terraform's state | under $0.01 | [$0.025 per GB](https://aws.amazon.com/s3/pricing/) |
| Everything else | $0 | Inside limits that do not expire, below |

| Free limit, for the whole account | Staging uses |
| --- | --- |
| [Lambda](https://aws.amazon.com/lambda/pricing/): 1 million requests, 400,000 GB-seconds | About 9,000 warm-up calls, plus real traffic |
| [CloudFront](https://aws.amazon.com/cloudfront/pricing/pay-as-you-go/): 10 million requests, 1 TB; 2 million function runs and 2 million key reads | One of each per request |
| [SQS](https://aws.amazon.com/sqs/pricing/): 1 million requests | **About 650,000 even when idle**, because Lambda keeps asking the queue for work (an estimate). Production will go over, at about $0.40 per extra million |
| [CloudWatch](https://aws.amazon.com/cloudwatch/pricing/): 10 alarm metrics, 10 custom metrics, 3 dashboards, 5 GB of logs | 9, 2, 1, and little |
| [Scheduler](https://aws.amazon.com/eventbridge/pricing/): 14 million runs | About 9,000 |
| [KMS](https://aws.amazon.com/kms/pricing/): 20,000 requests | A few for each cold start, to read secrets |

CloudWatch counts every metric an alarm reads, not every alarm. Production needs 6 more, so 5 will cost $0.10 each.

## Read more

- [Runbooks](docs/runbooks/README.md): first setup, and what to do when an alarm fires
- [Engineering standards](https://github.com/sangh-social/monolith-backend/blob/staging/docs/engineering-standards.md), topics 15, 16, 18 and 19: the rules this follows
- [Security](SECURITY.md): how to report a problem
