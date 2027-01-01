# 4. Email

Login codes are sent with Amazon SES. AWS puts new senders in a **sandbox**: emails reach only addresses you have verified, at most 200 a day. That is enough for staging.

## Check the domain

Step 3 already added the DNS records. In the console, open **Amazon SES**, then **Identities**. Your domain must say **Verified**. It can take up to 72 hours, but usually takes minutes once the NS records work.

## Verify the addresses you test with

For each person who signs in to staging:

1. **Identities**, **Create identity**, **Email address**.
2. Enter the address. AWS sends it a link, which its owner must click.

These addresses are added by hand, because this repository is public.

## Before the beta

Ask AWS to lift the sandbox: **Amazon SES**, **Get set up**, **Request production access**. Choose **Transactional**, and say that you send only login codes that people ask for. An answer usually takes a day. Ask early, because they may say no the first time.
