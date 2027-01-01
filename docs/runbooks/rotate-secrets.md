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

If it stops with an error, run it again: it continues where it stopped. Until then requests keep working, with the old value. `make secrets` also notices a half-finished change, and tells you to finish it instead of making it worse.

Wait 10 minutes, until CloudFront sends the new value everywhere. Then end the old one:

```sh
make end-rotation ENV=staging
```

Do not start a second rotation within those 10 minutes.

**`JWT_KEY`:** first save the old value as `JWT_KEY_PREVIOUS`, or everyone is signed out. You can read it in the console, under **Systems Manager**, **Parameter Store**, **Show decrypted value**. Make the new one with `openssl rand -base64 32`.

```sh
make secret ENV=staging NAME=JWT_KEY_PREVIOUS
make secret ENV=staging NAME=JWT_KEY
make restart ENV=staging
```

Access tokens last 15 minutes, so you can delete `JWT_KEY_PREVIOUS` an hour later.

**`INTERNAL_SECRET` and `REVIEW_ACCOUNT_CODE`:** `make secret`, then `make restart`.
