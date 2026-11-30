# DevOps Assessment

Terraform and IAM policy solutions for five tasks. Written answers and design reasoning are in [NOTES.md](NOTES.md); a step-by-step PDF is in [docs/DevOps_Assessment_Documentation.pdf](docs/DevOps_Assessment_Documentation.pdf).

> Status: validated offline only (`terraform fmt`, `init -backend=false`, `validate`, JSON parse). No `plan` or `apply` has been run against AWS.

## Layout

```
task1-ec2/                  Task 1 root module + Task 2 backend.tf
  modules/ec2-fleet/        reusable module (one variable drives all instances)
task2-remote-state/bootstrap/   S3 bucket + DynamoDB lock table
task3-iam/account-a/        groups, users, roleA, roleB   (Account A)
task3-iam/account-b/        roleC                         (Account B)
task4-ci-policy/            ci-policy.json + attachment to user ci
task5-bugfix/               fixed.tf (+ original-buggy.tf.txt)
scripts/validate.ps1        offline validation of everything
scripts/build_pdf.py        regenerates the PDF
NOTES.md                    design notes and required written answers
```

## Prerequisites

- Terraform >= 1.5 and AWS provider ~> 5.0 (downloaded by `terraform init`).
- For a real run only: AWS credentials for Account A and Account B, supplied by you. Nothing in this repo contains credentials.

## Validate without AWS

```powershell
powershell -ExecutionPolicy Bypass -File scripts\validate.ps1
```

This runs `terraform fmt -check`, `init -backend=false` and `validate` in every folder and parses the policy JSON. `init` downloads the AWS provider from the public registry; no AWS account is contacted.

## Placeholders to replace before a real run

| Value | Where | Default |
|---|---|---|
| Account A / B IDs | `account_a_id`, `account_b_id` variables | `000000000000` / `111111111111` |
| State bucket (globally unique) | `task2-remote-state/bootstrap` variable **and** `task1-ec2/backend.tf` | `devops-assessment-tfstate` |
| Lock table | same two places | `devops-assessment-tflock` |
| Key pairs | `task1-ec2/terraform.tfvars` | `assessment-web/app/db/cache/batch`, must already exist |
| Subnet / security groups | `task1-ec2/terraform.tfvars` (commented) | default VPC |
| roleC bucket | `bucket_name` in `task3-iam/account-b` and `task5-bugfix` | `account-b-shared-bucket` |
| CI policy resource names, account, region | `task4-ci-policy/ci-policy.json` | see [NOTES.md](NOTES.md) |

## Order of operations (real run)

1. `task2-remote-state/bootstrap`: `terraform init && terraform apply` (local state).
2. `task1-ec2`: `terraform init` (uses the S3 backend), `plan`, `apply`.
3. `task3-iam/account-a` (Account A credentials), then `task3-iam/account-b` (Account B credentials). The order matters; see NOTES.md.
4. `task4-ci-policy` (Account A, after step 3 creates user `ci`).
5. `task5-bugfix` is a standalone corrected snippet and does not need applying; Task 3's `account-b` already contains the same fix.

To try Task 1 without the remote backend, run `terraform init -backend=false` or temporarily rename `backend.tf`.

Create the key pairs first, for example:

```
aws ec2 create-key-pair --key-name assessment-web --query KeyMaterial --output text > assessment-web.pem
```

(`*.pem` is git-ignored.)

## Task summary

| Task | Where | Key points |
|---|---|---|
| 1 | `task1-ec2` | `for_each` over one map variable; 5 distinct types/volumes; `io2` on `db-01`; tags; `prevent_destroy` on `db-01`; ID and private-IP map outputs |
| 2 | `task2-remote-state`, `task1-ec2/backend.tf` | S3 backend + DynamoDB locking; explanation in NOTES.md |
| 3 | `task3-iam` | group1/group2, roleA (admin minus IAM), roleB (assume roleC only), roleC (one bucket, trusts roleB ARN) |
| 4 | `task4-ci-policy` | custom least-privilege policy for ECR push, ECS deploy, S3 read |
| 5 | `task5-bugfix` | principal `user/` -> `role/`; `s3:*` on `*` -> one bucket |
