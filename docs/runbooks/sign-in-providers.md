# Google and Apple sign-in

Both are optional. Until they are set up, the API runs and answers those two sign-ins with a 503. They need a backend version that includes task B10.

## Google

The client ids are not secret, because every installed app carries its own. Add them to `envs/staging/main.tf` in a pull request:

```hcl
google_client_ids = ["1-a.apps.googleusercontent.com", "1-b.apps.googleusercontent.com"]
```

Then `make apply STACK=staging` and `make restart ENV=staging`.

## Apple

You need the app's bundle id, your team id, and a key for **Sign in with Apple** from [Apple's developer site](https://developer.apple.com/account/resources/authkeys/list). Apple lets you download the key, a `.p8` file, only once.

```sh
make apple-sign-in ENV=staging
make restart ENV=staging
```

It checks your answers before saving anything, because the program refuses to start with only some of Apple's settings. Run both commands right after each other. If the first one fails halfway, run it again at once.

It also creates `APPLE_TOKEN_KEY`, which encrypts the tokens that Apple gives us. **Keep a copy** in a password manager: without it we cannot tell Apple when someone deletes their account. To see it: **Systems Manager**, **Parameter Store**, `/sangh/staging/APPLE_TOKEN_KEY`, **Show decrypted value**.

Do not change `APPLE_TOKEN_KEY` yet. The backend cannot encrypt the stored tokens again, so the old key would be needed for ever. `APPLE_TOKEN_KEY_PREVIOUS` is for that change and has no command here until the backend can do it.
