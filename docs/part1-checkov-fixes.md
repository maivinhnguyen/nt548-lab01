# Part 1 – Fixing the Checkov findings (Terraform)

Result: **Passed 30, Failed 0, Skipped 6** (`checkov -d terraform --framework terraform`).

## 0. What Checkov does and why we use it

Checkov is a *static analysis* tool for Infrastructure-as-Code. It reads the
Terraform files **before anything is deployed** and compares every resource
against hundreds of security / compliance rules (CIS AWS Benchmark, AWS best
practices). Running it in GitHub Actions means insecure infrastructure is
blocked at the pull-request stage, instead of being found after it is already
running in AWS ("shift-left security").

For every failed check there are only two correct answers:

1. **Fix it** – change the code so the resource becomes secure.
2. **Skip it with a written reason** – when the "insecure" thing is actually a
   requirement of the lab, or when Checkov is wrong (false positive).
   Syntax, placed inside the resource block:
   `#checkov:skip=<CHECK_ID>:<reason>`
   The reason is stored in the report, so a reviewer (the teacher) can see the
   decision was deliberate, not ignored.

Simply deleting the check or turning Checkov off is **not** acceptable – it
hides the problem.

## 1. Fixes made earlier (commit "Fix Checkov findings")

| Check | Problem | Fix | Why it matters |
|---|---|---|---|
| CKV_AWS_79 | Instance metadata service v1 enabled | `metadata_options { http_tokens = "required" }` | IMDSv1 can be abused through SSRF to steal the instance's IAM credentials (Capital One breach, 2019). IMDSv2 requires a session token. |
| CKV_AWS_8 | Root disk not encrypted | `root_block_device { encrypted = true }` | If a disk/snapshot leaks, the data cannot be read without the KMS key. |
| CKV_AWS_126 | No detailed monitoring | `monitoring = true` | CloudWatch metrics every 1 min instead of 5 min – faster detection of problems. |
| CKV_AWS_135 | Not EBS-optimized | `ebs_optimized = true` | Dedicated bandwidth to EBS, disk I/O does not compete with network traffic. |
| CKV_AWS_23 | Security group rules have no description | added `description` to every rule | Auditors need to know *why* each port is open. |
| CKV2_AWS_11 | No VPC Flow Logs | skipped | Needs an IAM role + CloudWatch Logs (cost, and student accounts cannot create IAM roles). |
| CKV2_AWS_12 | Default SG allows traffic | skipped | Lab 1 explicitly requires this default security group configuration. |
| CKV_AWS_382 | Egress to 0.0.0.0/0 | skipped | Instances must reach the Internet (public via IGW, private via NAT) – a Lab 1 requirement, tested by `test_req09` and `test_req16`. |

## 2. Fixes made in this step (the remaining 6 failures)

### 2.1 CKV2_AWS_41 – "Ensure an IAM role is attached to EC2 instance" → **FIXED**

**Problem:** both EC2 instances had no IAM role.

**Why it matters:** without a role, any program on the instance that needs AWS
access must use long-lived access keys stored on disk – they can be stolen and
never expire. With a role (through an *instance profile*), AWS gives the
instance short-lived, automatically rotated credentials. A role also allows
AWS Systems Manager (Session Manager) to manage the instance.

**Fix:**
- `terraform/variables.tf`: new variable `instance_profile_name`, default
  `LabInstanceProfile`.
- `terraform/main.tf`: pass it into the `ec2` module.
- `terraform/modules/ec2/main.tf`: `iam_instance_profile = var.instance_profile_name`
  on both instances.

**Why we use an existing profile instead of creating a new role:** we use an
AWS Academy / student account, which **does not allow `iam:CreateRole`**.
AWS Academy already provides a role `LabRole` with an instance profile
`LabInstanceProfile`, so we attach that one. On a normal AWS account you would
instead create `aws_iam_role` + `aws_iam_instance_profile` with least-privilege
permissions (e.g. `AmazonSSMManagedInstanceCore`).

### 2.2 CKV_AWS_88 – "EC2 instance should not have public IP" → **SKIPPED (requirement)**

**Why Checkov complains:** a public IP makes the instance reachable from the
whole Internet, increasing the attack surface.

**Why we keep it:** the public instance is the **bastion host** of Lab 1. The
lab requires SSH from the Internet into it, and then SSH through it into the
private instance (`test_req10`, `test_req12`, `test_req13`). Without a public IP
the requirement cannot be met.

**Compensating control:** its security group only allows TCP 22 from a single
IP (`my_ip_cidr`, /32), and IMDSv2 + encrypted disk are enabled. The private
instance still has no public IP, so it passes this check.

### 2.3 CKV2_AWS_19 – "EIP addresses should be attached to EC2 instances" → **SKIPPED (false positive)**

**Why Checkov complains:** an Elastic IP that is allocated but unused costs
money and is a forgotten resource.

**Why it is wrong here:** our EIP is used by the **NAT Gateway**
(`aws_nat_gateway.this.allocation_id = aws_eip.nat.id`). The rule only checks
for EC2 instances, so it does not recognise NAT Gateway usage. The EIP is in
use.

### 2.4 CKV2_AWS_5 – "Security Groups should be attached to another resource" (×2) → **SKIPPED (false positive)**

**Why Checkov complains:** unused security groups are clutter and can be
attached by mistake later.

**Why it is wrong here:** the groups *are* attached – they are output from the
`security_groups` module and passed into the `ec2` module as `public_sg_id` /
`private_sg_id` (`vpc_security_group_ids`). Checkov's graph cannot follow a
value through module outputs → module inputs, so it thinks they are unused.
After deployment, `test_req14` and `test_req15` prove each instance has exactly
its security group attached.

### 2.5 Other clean-ups in this step

- **Wrong rule descriptions:** all four SG rules had the same text
  "Allow SSH from authorized IP", even the egress rules. Rewritten so each
  describes what the rule actually does (CKV_AWS_23 only checks that a description
  exists, but a wrong description is worse than none).
- **Region changed to `us-east-1`** (student account restrictions in
  ap-southeast-2): `variables.tf` (`region`, `availability_zone = us-east-1a`),
  `versions.tf` (backend region), `tests/test.py` (default `AWS_REGION`),
  `terraform.tfvars.example`.
- **Line endings:** files had Windows CRLF endings, which makes git show every
  file as modified. Converted to LF and added `.gitattributes`
  (`* text=auto eol=lf`) so it stays consistent.
- **`.venv/`** added to `.gitignore` so the Python virtual environment is not committed.

## 3. How to verify

```bash
source .venv/bin/activate
checkov -d terraform --framework terraform          # expect: Failed checks: 0
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false && terraform -chdir=terraform validate
```

Show the teacher the skipped checks and their reasons:

```bash
checkov -d terraform --framework terraform | grep -A3 SKIPPED
```

In GitHub Actions the `checkov` job is now green, so `plan` (and on `main`,
`apply`) can run.

## 4. Summary table for the report

| Check | Resource | Decision | Reason |
|---|---|---|---|
| CKV2_AWS_41 | aws_instance.public / private | Fixed | Attached `LabInstanceProfile` (temporary credentials instead of access keys) |
| CKV_AWS_88 | aws_instance.public | Skipped | Bastion host must be public (Lab 1); SSH limited to one IP |
| CKV2_AWS_19 | aws_eip.nat | Skipped | False positive: EIP used by NAT Gateway |
| CKV2_AWS_5 | aws_security_group.public / private | Skipped | False positive: attached via module input |
| CKV_AWS_382 | both SGs | Skipped | Internet egress required (NAT/IGW tests) |
| CKV2_AWS_11 | aws_vpc.this | Skipped | Flow logs need IAM role, not allowed on student account |
| CKV2_AWS_12 | aws_vpc.this | Skipped | Default SG configuration required by Lab 1 |
