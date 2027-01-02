# 1. AWS account

Two sign-ins matter. The **root user** is the email address that created the account: it can do anything, so lock it away. For daily work you get your own user, which signs in for a few hours at a time and leaves no permanent key on your computer.

## Lock the root user

1. Sign in at [console.aws.amazon.com](https://console.aws.amazon.com) as the root user.
2. Open your account name at the top right, then **Security credentials**.
3. Under **Multi-factor authentication (MFA)**, assign a device. An authenticator app or a passkey is fine.
4. Under **Access keys**, delete any that exist.

If the account was used before, also look for leftovers:

5. Open **Billing and Cost Management** and check last month's bill. Our budget counts everything in the account, so delete what you no longer use.
6. Open **IAM**, then **Users**. Remove users and access keys you do not recognise or need.
7. In **IAM**, then **Identity providers**, check whether `token.actions.githubusercontent.com` is there. If it is, tell whoever maintains this repository before step 2 of the setup: AWS allows only one.

## Check how many functions may run at once

Anyone can call the API's address, so this number decides how much a flood of requests can cost. Old accounts often have 1,000, new ones 10.

1. Choose the region **Singapore** at the top right.
2. Open **Service Quotas**, **AWS services**, **AWS Lambda**, **Concurrent executions**. Note the **applied** value.
3. **10, as in our account on 2 January 2027:** nothing to do. The quota itself is the limit, and `api_reserved_concurrency` in `envs/staging/main.tf` is `-1`.
4. **110 or more:** set `api_reserved_concurrency = 10` in a pull request before you apply staging, or nothing limits the cost. AWS always keeps 100 for other functions, so it refuses 10 below a quota of 110.

## Create your own user

This uses IAM Identity Center, which AWS recommends for people. It is free. It also creates an AWS "organization" around your account, which is free and changes nothing else.

1. Choose the region **Singapore** at the top right. Identity Center stays in the region where you enable it.
2. Open **IAM Identity Center** and choose **Enable**.
3. Under **Users**, add yourself. Accept the email invitation, set a password and register an MFA device.
4. Under **Permission sets**, create one: **Predefined**, then **AdministratorAccess**. Set the session duration to 4 hours.
5. Under **AWS accounts**, tick your account, choose **Assign users or groups**, and pick your user and that permission set.
6. On the Identity Center **Dashboard**, note the **AWS access portal URL**.

## Connect this repository

Write this to `~/.aws/config`, with your own values. The account id is the 12-digit number under your account name.

```ini
[profile sangh]
sso_session = sangh
sso_account_id = 123456789012
sso_role_name = AdministratorAccess
region = ap-southeast-1

[sso-session sangh]
sso_start_url = https://d-example.awsapps.com/start
sso_region = ap-southeast-1
sso_registration_scopes = sso:account:access
```

Then:

```sh
make login    # prints a link and a code; open it in your browser
make whoami   # must show your account and AdministratorAccess
```

Sign in again with `make login` whenever a command says that the token has expired. Sign out of the root user and do not use it again.

Do not replace this with the newer `aws login` command. There is a [report](https://github.com/hashicorp/terraform-provider-aws/issues/52055) that its sign-in fails for certificates and CloudFront, which we need.
