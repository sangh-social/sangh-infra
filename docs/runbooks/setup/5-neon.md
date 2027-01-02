# 5. Neon

The database is created by hand once. Terraform does not know about it, so no Terraform mistake can delete it.

## Create the project

1. Sign up at [neon.com](https://neon.com) on the **Free** plan, with two-factor sign-in.
2. Create a project:
   - Name: `sangh-staging`. Production gets a project of its own later.
   - Postgres version: **17**, the same as in development.
   - Region: **AWS Asia Pacific (Singapore)**. It can never be changed.
   - Database name: `sangh`.
3. In the project's settings, set the compute size to **0.25 CU** at most and minimum, and leave it to sleep after 5 minutes. The free plan has 100 CU-hours a month, which is about 13 hours awake a day.

## Create the two database users

The program signs in as `sangh_app`, which cannot change the tables. Only deploys use `sangh_migrator`, which can.

1. In **Connect**, turn **Connection pooling** off and choose the database `sangh`. This is the **direct** address. You need two parts of it: the host, between `@` and `/`, and the password of the owner, `neondb_owner`.
2. Make two passwords, and keep them until step 7 in a password manager. Neon wants small letters, capitals, numbers and symbols, or it answers `insecure password`. These symbols are safe in an address:

   ```sh
   echo "Sg-$(openssl rand -hex 24)-Mk"   # MIGRATOR_PASSWORD
   echo "Sg-$(openssl rand -hex 24)-Ak"   # APP_PASSWORD
   ```

3. In the `monolith-backend` folder, on its `staging` branch, run this in `bash`. `read -rs` keeps what you paste off the screen and out of your shell history, and no password is part of a command that other programs can see.

   ```sh
   read -r  PGHOST             # paste the host, press Enter
   read -rs PGPASSWORD         # paste the owner's password, press Enter
   read -rs MIGRATOR_PASSWORD  # paste, press Enter
   read -rs APP_PASSWORD       # paste, press Enter
   export PGHOST PGPASSWORD MIGRATOR_PASSWORD APP_PASSWORD

   docker run --rm -i -e PGHOST -e PGPASSWORD -e MIGRATOR_PASSWORD -e APP_PASSWORD \
     -e PGUSER=neondb_owner -e PGDATABASE=sangh -e PGSSLMODE=require \
     postgres:17-alpine psql < deploy/postgres/roles.sql

   unset PGHOST PGPASSWORD MIGRATOR_PASSWORD APP_PASSWORD
   ```

   It prints lines such as `CREATE ROLE` and `GRANT`, and none with `ERROR`. It is safe to run again, but `unset` has cleared the four values, so enter them first.

   If it says `could not translate host name`, your network's DNS does not find Neon. Add `--dns 8.8.8.8 --dns 1.1.1.1` after `docker run`.

## Build the two addresses for step 7

Take them from **Connect**, then change the user, the password and the end. `verify-full` makes the program check that it really talks to Neon.

| Secret | Address | Looks like |
| --- | --- | --- |
| `DATABASE_URL` | **Pooled**: the host contains `-pooler` | `postgres://sangh_app:<APP_PASSWORD>@ep-…-pooler.….neon.tech/sangh?sslmode=verify-full` |
| `MIGRATOR_DATABASE_URL` | **Direct**: no `-pooler` | `postgres://sangh_migrator:<MIGRATOR_PASSWORD>@ep-….….neon.tech/sangh?sslmode=verify-full` |
