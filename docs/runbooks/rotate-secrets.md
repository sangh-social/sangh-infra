# Change a secret

Do this when a secret may have leaked, or when someone who knew it leaves. The functions read secrets only when they start, so each change ends with a restart.

**Database password:** set it in Neon for that user, then:

```sh
make secret ENV=staging NAME=DATABASE_URL   # or MIGRATOR_DATABASE_URL, which needs no restart
make restart ENV=staging
```

Requests fail between the two, for about a minute.

**The secret between CloudFront and the API:** no request fails, because the API accepts the old and the new value during the change.

```sh
make rotate-origin-secret ENV=staging
```

The old value keeps working until you remove it. Wait 10 minutes for CloudFront, then:

```sh
AWS_CLI_VERSION=2.44.11 AWS_PROFILE=sangh AWS_REGION=ap-southeast-1 \
  scripts/aws.sh ssm delete-parameter --name /sangh/staging/ORIGIN_SECRET_PREVIOUS
make restart ENV=staging
```

**`JWT_KEY`:** first save the old value as `JWT_KEY_PREVIOUS`, or everyone is signed out. You can read it in the console, under **Systems Manager**, **Parameter Store**, **Show decrypted value**. Make the new one with `openssl rand -base64 32`.

```sh
make secret ENV=staging NAME=JWT_KEY_PREVIOUS
make secret ENV=staging NAME=JWT_KEY
make restart ENV=staging
```

Access tokens last 15 minutes, so you can delete `JWT_KEY_PREVIOUS` an hour later.

**`INTERNAL_SECRET` and `REVIEW_ACCOUNT_CODE`:** `make secret`, then `make restart`.
