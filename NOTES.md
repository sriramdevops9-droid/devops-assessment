# NOTES

Design decisions and written answers for the five tasks. Terraform was only validated offline (`fmt`, `init -backend=false`, `validate`); nothing has been applied to AWS.

## Task 1 - Multi-instance EC2

**How it works.** `task1-ec2/modules/ec2-fleet` takes one variable, `instances`, a map of `name => { instance_type, volume_type, volume_size, key_name, iops?, protected? }`. Adding or removing a map entry adds or removes an instance; no resource blocks change. The five instances in `terraform.tfvars` all differ in instance type, volume type, size and key pair, and `db-01` uses `io2` (with `iops = 3000`).

**Tags.** Every instance gets `Name` (the map key), `Environment` and `Owner`. The root volumes carry the same tags.

**Which instance is protected, and why: `db-01`.** It is the stateful node (an `io2` volume sized and provisioned for a database). Destroying or replacing it is the one change that loses data and cannot be undone by re-running Terraform. The others are stateless and can be rebuilt from code.

**Why there are two resource blocks.** `lifecycle { prevent_destroy = true }` must be a literal; it cannot depend on `each.key`. The module therefore splits the single `instances` variable into `protected` and `standard` sets and feeds each to its own `for_each` block. There is still only one input variable and no hardcoded instance, and a validation rule enforces exactly one `protected = true`.

**Belt and braces.** The protected instance also sets `disable_api_termination = true`, so AWS refuses termination even if someone removes the Terraform lifecycle rule or uses the console/CLI.

**Other safeguards.** Validation rules require at least one `io1`/`io2` volume, require `iops` for those types, and restrict `volume_type` to values valid for a root volume. Root volumes are encrypted and IMDSv2 is required.

**Outputs.** `instance_ids` (name -> ID) and `instance_private_ips` (name -> private IP), merged from both resource blocks.

## Task 2 - Remote state and locking

**Added.** `task2-remote-state/bootstrap` creates an S3 bucket (versioned, encrypted, public access blocked, TLS-only policy) and a DynamoDB table with hash key `LockID`. `task1-ec2/backend.tf` points the module at them. The bootstrap stack itself uses local state because it creates the backend (chicken-and-egg).

**What happens today with local state if two people run `apply` at the same time.**
Each person has their own `terraform.tfstate` on their own machine, so neither sees what the other is doing. Terraform's local lock is a file lock and only protects two runs on the same machine, not two engineers. Both plan against stale or different state, both call the AWS APIs, and the result is duplicate or conflicting resources, resources that exist in AWS but in nobody's state, and whichever state file is saved last overwriting the other (lost updates). If they share one state file through a shared drive or git, the last writer wins and can corrupt it.

**How the backend prevents it.**
State lives in one S3 object, so everyone reads and writes the same state. Before any operation that writes state, Terraform puts a lock item (keyed by `LockID`) in DynamoDB using a conditional write, which succeeds for only one caller. A second `apply` fails immediately with "Error acquiring the state lock" and shows who holds it, until the first run finishes and releases the lock. S3 versioning also lets a bad state be rolled back.

## Task 3 - Multi-account IAM and cross-account access

**What was built.**

| Account | Resource | Purpose |
|---|---|---|
| A | `group1`: `engine`, `ci` | Programmatic only. No login profile exists; a deny policy stops them from creating a console password for themselves. |
| A | `group2`: `alice.admin`, `bob.admin` | Console (login profile, reset required) and CLI (can create their own access keys). Self-service policy for password/MFA/keys. |
| A | `roleA` | `AdministratorAccess` plus an explicit `Deny iam:*`, so it is admin on everything except IAM. Trusted by group2 users, MFA required. |
| A | `roleB` | Only permission: `sts:AssumeRole` on `roleC` in Account B. Trusted only by `engine`. |
| B | `roleC` | `s3:*` on one named bucket (bucket ARN and `bucket/*`). Trust policy names `roleB`'s ARN only. |

**Assumptions to be aware of.**
- The brief does not say who may assume `roleA`/`roleB`. I let group2 assume `roleA`, and only `engine` assume `roleB`. `ci` is kept out of Account B on purpose: its permissions are exactly the Task 4 policy.
- Group membership alone grants nothing; permissions come through roles and the policies listed above.
- Account IDs are the placeholders from the brief (`000000000000`, `111111111111`); the provider's `allowed_account_ids` makes Terraform refuse to run against any other account.
- No access keys are created by Terraform, because they would be written to state in plain text. Create them out of band, or better, avoid them (see below).
- Initial console passwords for group2 are stored in state (sensitive output). They are one-time and must be reset at first sign-in; the S3 state bucket is encrypted.
- `AdministratorAccess` with `Deny iam:*` also blocks `iam:PassRole` and service-linked-role creation, which some services (for example first-time ELB or ECS setup) need. That is the literal reading of "except IAM"; a production roleA would add a narrow `iam:PassRole` / `iam:CreateServiceLinkedRole` allowance.

**Apply order.** Account A first, then Account B. IAM rejects a role-ARN principal that does not exist, so `roleB` must exist before `roleC`'s trust policy is created. `roleB` refers to `roleC` only by ARN string, which IAM does not validate, so there is no circular dependency.

### Would I give `engine` and `ci` IAM users with access keys in real production?

No. Long-lived keys are the most common way AWS accounts get compromised: they leak into logs, repos, laptops and build output, they do not expire, and rotation is manual. What I would do instead:
- **`ci`:** use OIDC federation. The CI system (GitHub Actions, GitLab, Jenkins with OIDC) presents a short-lived token and assumes an IAM role, restricted by trust-policy conditions on repo and branch. No stored secret exists, and credentials last about an hour.
- **`engine`:** if it runs on AWS, give the workload an IAM role (EC2 instance profile, ECS task role, or IRSA on EKS). If it runs outside AWS, use IAM Roles Anywhere (certificate-based) or workload identity.
- **Humans:** IAM Identity Center (SSO) with MFA rather than IAM users, so group2 would also be replaced.
- If an IAM user with keys is truly unavoidable (some legacy tool): least-privilege policy, keys in Secrets Manager, rotation every 90 days or less, key-age and last-used alerts, an IP/VPC-endpoint condition, and CloudTrail monitoring.

The users exist here because the assignment asks for them.

### Why trust `roleB`'s ARN and not the whole Account A root in `roleC`'s trust policy?

`arn:aws:iam::000000000000:root` means "the account", not "the root user". Trusting it delegates the decision to Account A: any principal in that account (any user, any role, any compromised access key or EC2 instance) that Account A's admins grant `sts:AssumeRole` on `roleC` can assume it. Account B loses control over who can reach its bucket, and anyone with IAM rights in Account A can widen access without Account B being involved.

Trusting `arn:aws:iam::000000000000:role/roleB` means only that one role can ever satisfy the trust policy, no matter what Account A does with its other identities. It enforces least privilege and a small blast radius, and gives a clear audit trail (`roleB` in CloudTrail). Cross-account access needs an allow on both sides, so the ARN trust in Account B and the `sts:AssumeRole` permission on `roleB` in Account A must both exist; pinning the ARN means Account B is the one that decides. One trade-off: IAM stores the principal's unique ID, so if `roleB` is deleted and recreated, `roleC`'s trust must be re-applied.

## Task 4 - Least-privilege policy for `ci`

`task4-ci-policy/ci-policy.json` is a custom inline policy (not a managed one) attached to `ci` by `task4-ci-policy/main.tf`. Resource names in it are placeholders: repo `app-repo`, cluster `app-cluster`, service `app-service`, task roles `app-task-role` / `app-task-execution-role`, bucket `app-build-artifacts`, region `us-east-1`, account `000000000000`.

| Need | Statement |
|---|---|
| Docker login | `ecr:GetAuthorizationToken` on `*` (AWS does not allow scoping this action). |
| Push image | The five push actions (`BatchCheckLayerAvailability`, `InitiateLayerUpload`, `UploadLayerPart`, `CompleteLayerUpload`, `PutImage`) on one repository ARN only. |
| New task definition | `ecs:RegisterTaskDefinition` and `ecs:DescribeTaskDefinition` on `*` (no resource-level support). |
| Deploy to service | `ecs:UpdateService`, `ecs:DescribeServices` on one service ARN. |
| Task roles | `iam:PassRole` on the two named roles only, with `iam:PassedToService = ecs-tasks.amazonaws.com`. Registering a task definition with those roles fails without it. |
| Read artifacts | `s3:ListBucket` on the bucket, `s3:GetObject` on `bucket/*`. Read only. |

**Deliberately left out, and why.**
- **ECR pull and admin actions** (`BatchGetImage`, `GetDownloadUrlForLayer`, `DeleteRepository`, `BatchDeleteImage`, lifecycle/policy changes): the pipeline only pushes. Add the pull actions only if a build uses ECR as a cache source.
- **`ecs:CreateService`, `DeleteService`, `CreateCluster`, `RunTask`, `StopTask`:** deploying means updating an existing service, not creating or deleting infrastructure.
- **`ecs:DeregisterTaskDefinition`:** old revisions are harmless; deregistering is cleanup, not deploy.
- **Any `s3:Put*`, `Delete*` or other buckets:** the brief says read, not write. A CI that can write the artifact bucket it also reads from could be used to tamper with artifacts.
- **`iam:PassRole` on `*`:** this is the classic privilege-escalation path. It is pinned to two roles and one service.
- **`ecs:*` or `ecr:*` wildcards, `ecr:*` on other repos, other regions:** nothing outside the named repo, service and bucket.
- **`sts:AssumeRole`:** `ci` does not assume roles; it works directly with the three services above.
- **Logs/CloudWatch, secrets, KMS, EC2/VPC:** not required by the three stated jobs. Add them only when a concrete step fails for lack of them.

## Task 5 - Find and fix the bug

The fixed code is `task5-bugfix/fixed.tf`; the original is kept in `task5-bugfix/original-buggy.tf.txt`. The same fix is used in `task3-iam/account-b/main.tf`.

**Issue 1 - trust policy: `user/roleB` should be `role/roleB`.**
`roleB` is an IAM role, not an IAM user. The ARN `arn:aws:iam::000000000000:user/roleB` points at a user called `roleB` that does not exist. IAM checks principals when a trust policy is saved, so `aws_iam_role` fails with `MalformedPolicyDocument: Invalid principal in policy`. Even if a user with that name did exist, the trust would apply to that user only, and the role `roleB` would still be refused when it calls `sts:AssumeRole`, because the principal that makes the call is `...:role/roleB`, not `...:user/roleB`. The ARN's resource type has to match what the caller really is.

**Issue 2 - permissions policy: `s3:*` on `Resource = "*"`.**
This lets `roleC` do anything to every bucket and object in Account B, which defeats the whole point of a dedicated role for one bucket. It should be limited to the one bucket, and both ARNs are needed, because bucket-level actions (`ListBucket`, `GetBucketLocation`) apply to `arn:aws:s3:::BUCKET` while object-level actions (`GetObject`, `PutObject`, `DeleteObject`) apply to `arn:aws:s3:::BUCKET/*`. Using only one of them would silently break half the actions.

**Related requirement (not a bug in the snippet).** Cross-account assumption needs an allow on both sides: the trust policy above in Account B, and an identity policy on `roleB` in Account A allowing `sts:AssumeRole` on `roleC`'s ARN. Task 3 adds the second half.
