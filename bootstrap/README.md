# bootstrap

The shared foundation for all cert-* projects: VPC, DNS zones, IAM roles,
buckets, the license secret container and the budget.

**Applied by hand only. Never by CI.**

## First apply

```sh
cp terraform.tfvars.example terraform.tfvars   # set budget_email
tofu init
tofu apply
```

## Move state into the bucket

After the first apply, create `backend.tf`:

```hcl
terraform {
  backend "s3" {
    bucket       = "cert-tfstate-321051512565"
    key          = "cert-infra/bootstrap.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}
```

then:

```sh
tofu init -migrate-state
rm terraform.tfstate terraform.tfstate.backup
```

## Manual steps

1. **Delegate DNS.** In Google DNS for trentonvanderwert.com, add an `NS` record
   for `cert` with the four servers from `tofu output public_zone_name_servers`.
   Check: `dig NS cert.trentonvanderwert.com @1.1.1.1`
2. **Upload the Teleport license.** It never goes through OpenTofu or git:
   ```sh
   aws secretsmanager put-secret-value \
     --secret-id cert-teleport/license \
     --secret-string file://license.pem
   ```
