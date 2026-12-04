# DevOps Module 8 Assignment — Recreating the Module 7 Three-Tier VPC in Terraform

The Module 8 task is to take the Module 7 three-tier architecture and rebuild it
**entirely as code**, with no console clicks and no manually created resources.
The React + Spring Boot application from Module 7 is redeployed unchanged on the
new stack (its header therefore still reads “Module 7 Assignment”).

The result is a production-style three-tier AWS environment:
one VPC across two Availability Zones, public/private application/private
database subnets, a bastion, an internet-facing Application Load Balancer, an
Auto Scaling group running a **React + Spring Boot** application, and a private
**PostgreSQL RDS** instance. State lives in S3 with DynamoDB locking, and the
whole stack is created with one command and destroyed with one command.

> **Nothing was created or changed by hand in the AWS Console.** Every resource
> in this repository is managed by Terraform.

![Architecture](docs/architecture.svg)

<p align="center">
  <img src="screenshots/04-app-instance-1.png" alt="React application served through the ALB from a private EC2 instance" width="900">
</p>

---

## Contents

- [Architecture](#architecture)
- [Repository layout](#repository-layout)
- [Network design and CIDR map](#network-design-and-cidr-map)
- [Design decisions](#design-decisions)
- [Security model](#security-model)
- [Prerequisites](#prerequisites)
- [Deployment guide](#deployment-guide)
- [Access and verification](#access-and-verification)
- [Lifecycle demonstration](#lifecycle-demonstration)
- [Deployed values](#deployed-values-at-capture-time)
- [Outputs](#outputs)
- [Screenshots](#screenshots)
- [Cleanup](#cleanup)
- [Staging vs. production](#staging-vs-production)
- [Troubleshooting](#troubleshooting)

---

## Architecture

| Tier | Subnets | What runs there | Internet access |
|------|---------|-----------------|-----------------|
| Public | `10.20.0.0/24`, `10.20.1.0/24` (2 AZs) | Internet-facing ALB, bastion, NAT gateways | Inbound 80/443 to the ALB; inbound 22 to the bastion only from the operator CIDR |
| Private application | `10.20.10.0/24`, `10.20.11.0/24` (2 AZs) | Auto Scaling group (min 2) running React + Spring Boot behind nginx | Outbound only, via NAT (80/443) |
| Private database | `10.20.20.0/24`, `10.20.21.0/24` (2 AZs) | RDS for PostgreSQL 16, private DB subnet group | None — the DB route table has no default route |

Traffic path:

```
Internet :80
   │
   ▼
Application Load Balancer (public subnets, SG allows only 80/443)
   │  HTTP :80, SG reference only
   ▼
nginx + React  →  /api/*  →  Spring Boot :8080   (private app subnets, ASG)
   │  PostgreSQL :5432, SG reference only
   ▼
RDS PostgreSQL (private DB subnets, no internet route)
```

Administrative path:

```
Your laptop (operator CIDR) --SSH:22--> Bastion (public subnet) --SSH:22--> private app instance
```

The deployed rule used `103.234.119.80/29`, the narrow range of public addresses
that this connection's ISP rotates between. A single `/32` broke as soon as the
ISP moved the connection from `.83` to `.84`, so the rule was scoped to the
smallest range that stayed usable. It is still not internet-wide: no
`0.0.0.0/0` rule exists on port 22.

### Modules

| Module | Responsibility | Reusable inputs |
|--------|----------------|-----------------|
| [`modules/vpc`](modules/vpc/README.md) | VPC, 6 subnets, IGW, NAT, 3 route tables | CIDR, AZs, subnet CIDRs, NAT mode |
| [`modules/security`](modules/security/README.md) | 4 least-privilege security groups | VPC, operator CIDR, ports |
| [`modules/alb`](modules/alb/README.md) | ALB, target group, HTTP/HTTPS listeners | Subnets, SGs, cert ARN |
| [`modules/compute`](modules/compute/README.md) | Bastion, ASG, launch template, IAM, artifacts, key pair | Subnets, SGs, target group, DB endpoint, sizing |
| [`modules/rds`](modules/rds/README.md) | PostgreSQL, DB subnet group, SSM secret | Subnets, SG, class, Multi-AZ |

The root configuration only **wires module outputs to module inputs** — no
resource IDs, subnet IDs or ARNs are hard-coded anywhere.

---

## Repository layout

```
.
├── bootstrap/                 # separate config: S3 state bucket + DynamoDB lock table
│   ├── main.tf  variables.tf  outputs.tf  README.md
├── modules/
│   ├── vpc/                   # variables.tf, outputs.tf, README.md
│   ├── security/
│   ├── alb/
│   ├── compute/               # includes templates/user_data.sh.tpl
│   └── rds/
├── app/
│   ├── frontend/              # React 18 + Vite (2 pages)
│   └── backend/               # Spring Boot 3 / Java 17 REST API
├── envs/                      # production & staging tfvars + backend config examples
├── scripts/build-app.ps1|.sh  # builds the jar and the React bundle
├── docs/architecture.svg
├── screenshots/               # every required screenshot, embedded below
├── main.tf  variables.tf  outputs.tf  versions.tf
├── terraform.tfvars.example
├── .gitignore
└── README.md
```

---

## Network design and CIDR map

**VPC: `10.20.0.0/16` — 65,536 addresses.**

Why this range:

- It is a private (RFC 1918) range and does not overlap the common `10.0.0.0/16`
  or `192.168.0.0/16` defaults, so it can be peered later without re-addressing.
- A `/16` leaves room for 16 × `/20` blocks or 256 × `/24` blocks. Only six
  `/24` subnets are used today (1,506 usable addresses), which leaves most of the
  range for future tiers, endpoints or a second environment.
- Each subnet uses a `/24`: 251 usable IPs is ample for an ASG of 2–4 instances
  and leaves headroom for scaling, while keeping the route tables simple.

| Tier | AZ `ap-southeast-2a` | AZ `ap-southeast-2b` | Route table | Internet |
|------|----------------------|----------------------|-------------|----------|
| Public | `10.20.0.0/24` | `10.20.1.0/24` | public RT | `0.0.0.0/0` → IGW |
| Private app | `10.20.10.0/24` | `10.20.11.0/24` | app RT per AZ | `0.0.0.0/0` → NAT gateway in same AZ |
| Private DB | `10.20.20.0/24` | `10.20.21.0/24` | db RT | **no default route** |

Reserved space: `10.20.2.0/23`, `10.20.12.0/22`, `10.20.22.0/23` and the rest of
the `/16` are unused and available for growth.

---

## Design decisions

1. **Five local modules, no registry modules.** `vpc`, `security`, `alb`, `compute`
   and `rds` are all local and only communicate through outputs. A second
   environment reuses them unchanged.
2. **Two AZs, two NAT gateways.** Each AZ has its own NAT gateway and application
   route table, so losing an AZ does not break outbound access from the other.
   Set `nat_gateway_per_az = false` in the module for a cheaper single-NAT setup.
3. **Three separate route tables.** Public, application and database routing are
   independent. The database route table has no route at all, which is the
   simplest enforceable guarantee that RDS cannot reach the internet.
4. **Security groups reference each other, not CIDRs.** The ALB can only reach
   the app SG on port 80; the app can only reach the DB SG on 5432; SSH to the
   app comes only from the bastion SG. The only `0.0.0.0/0` ingress rules in the
   stack are 80/443 on the ALB.
5. **No long-lived database password in code.** Terraform generates a 24-character
   password, writes it to SSM Parameter Store as a `SecureString`, and grants the
   instance role read access to that single parameter. The password never exists
   in a committed file. `db_password` is a sensitive output.
6. **Artifacts, not build-on-boot.** The React bundle and Spring Boot jar are
   built once and uploaded to a private, encrypted S3 bucket. Instances pull them
   with an IAM role, so every instance runs the identical build.
7. **Immutable-ish compute.** The launch template is versioned; the ASG uses the
   latest version with a rolling instance refresh, and new instances bootstrap
   with zero manual steps.
8. **Remote state from day one.** The state bucket has versioning, SSE, public
   access blocking and a TLS-only bucket policy. DynamoDB (plus S3 lock files)
   provides state locking. Bootstrap is a separate configuration because the
   backend cannot create itself.
9. **Tags everywhere.** `Project`, `Environment`, `Owner` and `ManagedBy` are set
   as provider `default_tags`, and modules merge their own `Name`/`Tier`/`Module`
   tags on top.
10. **Target group attached as its own resource.** The account's organization SCP
    denies the Auto Scaling service-linked role's load-balancer validation, so
    `aws_autoscaling_group` refuses an inline `target_group_arns` during creation.
    The ASG and the target group are therefore connected with
    `aws_autoscaling_attachment`, which registers the same instances without that
    control-plane call. The resulting target group still shows both instances
    healthy, as captured in the screenshots.
11. **Content-addressed artifact uploads.** The S3 objects use `source_hash`
    rather than a hand-set `etag`; this avoids a permanent diff caused by S3's
    multipart ETag format and keeps repeated plans at “No changes”.

---

## Security model

| Security group | Ingress | Egress |
|----------------|---------|--------|
| `*-alb-sg` | 80, 443 from `0.0.0.0/0` | app SG :80 only |
| `*-bastion-sg` | 22 from `ssh_ingress_cidr` (operator range, `/29` in the deployed run) | app SG :22, 80/443, DNS |
| `*-app-sg` | 80 from ALB SG, 22 from bastion SG | DB SG :5432, 80/443, DNS |
| `*-db-sg` | 5432 from app SG | none |

Additional controls:

- IMDSv2 is **required** on both the bastion and the app launch template.
- EBS volumes and the RDS storage are encrypted.
- The S3 artifacts bucket blocks all public access and uses SSE.
- The state bucket denies non-TLS requests and has versioning enabled.
- The application binds PostgreSQL access to the app security group only; the
  database has `publicly_accessible = false`.
- The bastion allows SSH only from `ssh_ingress_cidr`. On the deployed network
  the ISP rotates inside `103.234.119.80/29`, so that narrow range is used; it is
  still a single operator range, not `0.0.0.0/0`.
- SSH private keys are generated locally at apply time into `keys/`, which is
  git-ignored, and are never printed by Terraform outputs.

---

## Prerequisites

| Tool | Version used |
|------|--------------|
| Terraform | `1.15.9` (pinned with `required_version`) |
| AWS provider | `~> 6.0` (pinned in every module) |
| AWS CLI | v2, authenticated to the target account |
| Java | 17 (Spring Boot 3.3) |
| Node.js | 18+ (React 18 / Vite 5) |
| Maven | 3.9 (auto-downloaded by the build script if missing) |

You need permissions to create VPC, EC2, IAM, RDS, ELB, S3, DynamoDB, SSM and
CloudWatch resources. The examples use `ap-southeast-2` because the AWS
organization's SCP for this account restricts other regions.

---

## Deployment guide

### 1. Bootstrap remote state (once per account)

```bash
cd bootstrap
terraform init
terraform plan -out bootstrap.tfplan
terraform apply bootstrap.tfplan

# Note the outputs, especially backend_config
cd ..
```

This creates the versioned, encrypted S3 bucket and the DynamoDB lock table.
Its own state stays local and is git-ignored.

### 2. Configure the backend and variables

```bash
cp envs/production.backend.hcl.example envs/production.backend.hcl
cp envs/production.tfvars.example envs/production.tfvars
```

Edit `envs/production.tfvars`:

- set `ssh_ingress_cidr` to **your own public IP** as a `/32`
  (for example `curl -s https://checkip.amazonaws.com`). If your ISP rotates
  addresses inside a small block, use the smallest range that covers it — this
  deployment used `/29`. Never use `0.0.0.0/0`.
- adjust sizing or CIDRs if needed

The `.tfvars` and backend files are git-ignored. No real value is committed.

### 3. Build the application

PowerShell:

```powershell
pwsh ./scripts/build-app.ps1
```

Bash:

```bash
./scripts/build-app.sh
```

Outputs: `app/backend/target/module7-app.jar` and `app/frontend/dist/`.

### 4. Initialise, validate and format

```bash
terraform init -backend-config=envs/production.backend.hcl
terraform fmt -check -recursive
terraform validate
```

### 5. Plan and apply

```bash
terraform plan -var-file=envs/production.tfvars -out=tfplan
terraform apply tfplan
```

The first apply takes roughly 12–18 minutes because of RDS, the ALB and the
Auto Scaling instances.

### 6. Refresh the instance inventory

The ASG instance IPs are read through a data source after the group exists. Run
one more plan/apply (or `terraform apply -refresh-only`) once the instances are
healthy:

```bash
terraform plan -var-file=envs/production.tfvars -out=tfplan2
terraform apply tfplan2
```

This also demonstrates a second plan/apply with no destructive changes.

### 7. Open the application

```bash
terraform output alb_url
```

Reload the page a few times. The instance ID and Availability Zone change,
proving the ALB is distributing traffic across both AZs.

---

## Access and verification

### SSH to the bastion

```bash
ssh -i keys/devops-m7-prod-bastion.pem ec2-user@$(terraform output -raw bastion_public_ip)
```

### SSH from the bastion to a private application instance

The evidence was captured with `ProxyCommand`: the bastion only forwards the TCP
stream, so the key never leaves the laptop.

```bash
ssh -i keys/devops-m7-prod-bastion.pem \
  -o "ProxyCommand=ssh -i keys/devops-m7-prod-bastion.pem -W %h:%p ec2-user@$(terraform output -raw bastion_public_ip)" \
  ec2-user@<app-private-ip> "hostname; hostname -I; curl -s -o /dev/null -w '%{http_code}\n' http://localhost/"
```

Agent forwarding (`ssh -A` then `ssh ec2-user@<app-private-ip>` from the bastion)
also works. Both methods keep port 22 closed to the internet at the app tier.

### Prove direct access fails

```bash
ssh -i keys/devops-m7-prod-bastion.pem ec2-user@<app-private-ip>
# ssh: connect to host 10.20.11.10 port 22: Connection timed out
```

The private subnet has no route from the internet and its security group only
accepts port 22 from the bastion group.

### Application and database checks

- `GET /api/health` — ALB health check (200)
- `GET /api/instance` — instance ID, AZ, hostname, private IP (IMDSv2)
- `GET /api/db` — inserts a row into `app_visits`, returns PostgreSQL version,
  total visits, distinct instances and latency

### Database password

```bash
aws ssm get-parameter --name "$(terraform output -raw db_secret_parameter_name)" \
  --with-decryption --query Parameter.Value --output text
```

---

## Lifecycle demonstration

The full lifecycle was executed and captured:

1. `terraform init` + `terraform fmt -check` + `terraform validate`
2. `terraform plan` → `Plan: 69 to add`
3. `terraform apply` → resources created and outputs shown. The first run hit a
   transient DNS resolution failure while saving state; the recovered state was
   pushed back and the remaining resources (launch template, ASG, target-group
   attachment) completed on the next apply.
4. A second change was planned and applied: `ssh_ingress_cidr` moved from the
   stale `/32` to the operator `/29`, and the artifact uploads were switched to
   `source_hash`. A follow-up plan reported `No changes`.
5. `terraform destroy` → all billable resources removed; only the state bucket
   and lock table remain.

Evidence is in [screenshots](#screenshots).

---

## Deployed values (at capture time)

These are the actual values printed by `terraform output` during the evidence run.
The stack was destroyed afterwards, so the public addresses are no longer live.

| Item | Value |
|------|-------|
| VPC | `vpc-09c5e4aec686d903f` (`10.20.0.0/16`) |
| Public subnets | `ap-southeast-2a` = `subnet-05631a536d27cf961`, `ap-southeast-2b` = `subnet-0db65c45c8a5cbf80` |
| Private app subnets | `ap-southeast-2a` = `subnet-0cd0c95ea3b45c848`, `ap-southeast-2b` = `subnet-097e296ee15e3fbbc` |
| Private DB subnets | `ap-southeast-2a` = `subnet-05604437bed427e0d`, `ap-southeast-2b` = `subnet-0f91fb2ea4a36266d` |
| ALB DNS | `devops-m7-prod-196642246.ap-southeast-2.elb.amazonaws.com` |
| Bastion public IP | `3.107.79.119` |
| App instances | `i-0f95acb779d54356d` = `10.20.10.185` (`2a`), `i-063fdec45ac14d138` = `10.20.11.10` (`2b`) |
| RDS endpoint | `devops-m7-prod-postgres.c7qquswkihzb.ap-southeast-2.rds.amazonaws.com:5432` |
| Artifact bucket | `devops-m7-prod-artifacts-eb7c7d01` |
| State bucket | `devops-m7-vpc-tfstate-210041263845` |
| Lock table | `devops-m7-tf-lock` |

---

## Outputs

| Output | Description | Sensitive |
|--------|-------------|:---------:|
| `vpc_id` | VPC ID | no |
| `vpc_cidr_block` | `10.20.0.0/16` | no |
| `subnet_ids_by_tier` | Public/app/db subnet IDs grouped by AZ | no |
| `route_table_ids` | Route table per tier | no |
| `availability_zones` | AZs in use | no |
| `nat_gateway_public_ips` | Elastic IPs of the two NAT gateways | no |
| `alb_dns_name` / `alb_url` | ALB DNS name and URL | no |
| `target_group_arn` | Application target group | no |
| `asg_name` | Auto Scaling group name | no |
| `bastion_public_ip` | Bastion public IP | no |
| `bastion_ssh_command` | Ready-to-run bastion SSH command | no |
| `app_instance_ids` | Running app instance IDs | no |
| `app_private_ips` | App instance ID → private IP | no |
| `db_endpoint` | RDS `host:port` | no |
| `db_name` / `db_username` | Database name and master user | no |
| `db_secret_parameter_name` | SSM SecureString parameter | no |
| `artifact_bucket_name` | Private S3 bucket holding the app artifacts | no |
| `db_password` | Generated DB password | **yes** |
| `ssh_private_key_path` | Local key path (file is git-ignored) | no |

---

## Screenshots

> Every screenshot is from this repository's real deployment on **4 December
> 2026**. Console views were taken in a temporary read-only federated console
> session (no IAM console user could be created because the organization SCP
> denies `iam:CreateLoginProfile`); terminal views are the actual command output.
> No resource was created or modified by hand.

### 1. Terraform plan summary

`Plan: 69 to add` — the full stack from an empty state.

![Terraform plan](screenshots/01-terraform-plan.png)

### 2. Terraform apply complete with outputs

The apply completed and printed the VPC, subnet, ALB, bastion, instance and RDS
values. `db_password` is marked `<sensitive>`.

![Terraform apply](screenshots/08-terraform-apply.png)

### 3. VPC resource map — six subnets and five route tables

Two public, two private application and two private database subnets across
`ap-southeast-2a` and `ap-southeast-2b`, each wired to the correct route table.

![VPC resource map](screenshots/02-vpc-resource-map.png)

### 4. Target group with both targets healthy

2 healthy, 0 unhealthy, one instance in each Availability Zone.

![Healthy target group](screenshots/03-target-group-healthy.png)

### 5. Application through the ALB — instance A

`ap-southeast-2b`, private IP `10.20.11.10`. PostgreSQL shows **connected**.

![ALB instance A](screenshots/04-app-instance-1.png)

### 6. Application through the ALB — instance B

`ap-southeast-2a`, private IP `10.20.10.185`. One reload reached the other AZ.

![ALB instance B](screenshots/05-app-instance-2.png)

### 7. Second page — instance and database details

The second React page reads its identity from IMDSv2 and queries RDS: database
name, engine version, round-trip time, row count and distinct instances seen.

![Instance details](screenshots/06-app-details.png)

### 8. SSH from the bastion to a private application server

Hostname `ip-10-20-11-10...` and private IP `10.20.11.10` match instance A; the
local nginx responds `200`. The private key stays on the laptop.

![Bastion SSH](screenshots/09-bastion-ssh.png)

### 9. Direct SSH from the laptop fails

The same key against the private IP times out: no internet route, and the app
security group only accepts 22 from the bastion group.

![Direct SSH blocked](screenshots/10-direct-ssh-denied.png)

### 10. Remote state in S3 and the lock held during apply

Bucket versioning is enabled, and the lock is visible in two places at once:
the S3 `.tflock` object and the DynamoDB item with `OperationTypeApply`.

![State bucket versioning](screenshots/07-state-bucket.png)

![State lock](screenshots/11-state-lock.png)

### 11. Terraform destroy complete

`Destroy complete! Resources: … destroyed.` — captured after the stack was torn
down, leaving only the state bucket and lock table.

![Terraform destroy](screenshots/12-destroy.png)

---

## Cleanup

```bash
terraform destroy -var-file=envs/production.tfvars
```

The captured run reported `Destroy complete! Resources: 70 destroyed.` After destroy,
no billable resources remain except the S3 state bucket and the DynamoDB lock
table, which are required to keep the history. To remove those too:

```bash
cd bootstrap
terraform destroy
```

---

## Staging vs. production

**Question:** How would you change this design to support separate staging and
production environments, and what are the trade-offs of your approach?

To support separate staging and production environments I would keep one root
configuration and one set of modules, and make the environment a composition
boundary rather than a code copy. Each environment gets its own tfvars file
(CIDR range, instance sizes, RDS class, Multi-AZ, retention), its own state key
in the versioned S3 bucket, and its own lock entry. A thin per-environment
wrapper runs `init` with the matching `-backend-config` and `plan`/`apply` with
the matching `-var-file`; CI assumes a different IAM role per environment,
ideally in separate AWS accounts. This gives blast-radius isolation and an
independent release cadence.

The trade-offs are real. Separate accounts give the strongest isolation and
clean quotas and billing, but add cross-account IAM, DNS and peering work.
Separate VPCs in one account are simpler and cheaper, but share quotas and make
a credential leak more dangerous. A shared state bucket with key prefixes is
cheap but concentrates access; one bucket per environment costs a little more
and needs lifecycle rules. I would avoid Terraform workspaces alone because
they share configuration and credentials, so it is too easy to apply production
changes with staging inputs. Production would use Multi-AZ RDS, deletion
protection, longer backups and NAT per AZ; staging would use single-AZ, one NAT
and short retention. Promotion would deploy the same immutable jar and React
bundle with environment-specific configuration from SSM, not rebuild per
environment.

---

## Troubleshooting

| Symptom | Check |
|---------|-------|
| Targets stay unhealthy | `/var/log/user-data.log` and `journalctl -u module7-app` on the instance; the ALB health path is `/api/health` |
| App page loads but DB is red | App SG must reach the DB SG on 5432; check the SSM parameter exists and the instance role can read it |
| `terraform init` asks for backend values | Run with `-backend-config=envs/production.backend.hcl` |
| Second apply shows app IPs as empty | Wait for instances to be `running` and healthy, then refresh |
| `destroy` fails on the log group or S3 bucket | Re-run destroy; buckets have `force_destroy` where safe |

---

## Cost

At the time of writing the stack used 2 × `t3.micro`, 1 × `t3.micro` bastion,
2 NAT gateways, 1 ALB, 1 × `db.t3.micro` RDS and a small amount of S3. It was
destroyed immediately after the evidence was captured, so only the state bucket
and lock table (pennies) remain.
