# SES health

**Means:** too many of our emails bounced (over 2%) or were marked as spam (over 0.05%). At 5% or 0.1%, AWS may stop our email, and then nobody can sign in with a code.

1. On the dashboard, see which of the two it is, and when it began. With few emails, one bounce can be enough.
2. **Bounces:** people or robots enter addresses that do not exist. In **Logs Insights**, check how often `/auth/email/start` is called and from which `ip`. If one address does it, the rate limits in the backend need to be stricter.
3. **Complaints:** someone receives codes they did not ask for. Look for the same pattern.
4. In **Amazon SES**, **Account dashboard**, check that sending is still allowed. If AWS paused it, the page says how to answer. Write what you changed.

Never test with invented addresses. Use [SES's own test addresses](https://docs.aws.amazon.com/ses/latest/dg/send-an-email-from-console.html), such as `success@simulator.amazonses.com`, which do not count.
