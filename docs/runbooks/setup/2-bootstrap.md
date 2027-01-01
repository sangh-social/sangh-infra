# 2. Bootstrap

Terraform remembers what it created in a file called the **state**. This step creates the bucket that keeps it, and lets GitHub Actions sign in to AWS without a stored key. It costs nothing worth counting.

```sh
make bootstrap
```

Terraform lists what it will create and asks. Read it, then type `yes`.

It writes `backend.hcl`, which tells the other folders where the bucket is, and copies its own state file to the bucket. Git ignores both files, because they hold your account id.

**On another computer:** create `backend.hcl` with one line, `bucket = "sangh-terraform-state-<account id>"`. To change `bootstrap/` there, first copy `bootstrap/terraform.tfstate` from the bucket into the `bootstrap` folder.
