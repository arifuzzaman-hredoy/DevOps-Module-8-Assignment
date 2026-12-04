# Bootstrap: Terraform remote state

This is a **separate Terraform configuration** that creates the S3 bucket and
DynamoDB table used by every other configuration in this repository. It is run
once, before the main stack, and intentionally keeps its own state locally
(the local `terraform.tfstate` is git-ignored).

## What it creates

| Resource | Purpose |
|----------|---------|
| `aws_s3_bucket.state` | Stores the main configuration's state file |
| `aws_s3_bucket_versioning.state` | Keeps every state revision |
| `aws_s3_bucket_server_side_encryption_configuration.state` | SSE-S3 encryption at rest |
| `aws_s3_bucket_public_access_block.state` | Blocks all public access |
| `aws_s3_bucket_policy.state` | Denies any non-TLS access |
| `aws_dynamodb_table.lock` | State locking (`LockID` hash key) |

## Usage

```bash
cd bootstrap
terraform init
terraform plan -out bootstrap.tfplan
terraform apply bootstrap.tfplan
```

Copy the `backend_config` output into `envs/production.backend.hcl` (or pass it
with `-backend-config`). The bucket name is derived from the AWS account ID so
it is globally unique.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `aws_region` | AWS region for the backend resources | `string` | `ap-southeast-2` | no |
| `project_name` | Project name used for tagging and naming | `string` | `devops-m7-vpc` | no |
| `owner` | Value of the `Owner` tag | `string` | `arifuzzaman-hredoy` | no |
| `state_bucket_name` | Explicit bucket name; empty derives it from the account ID | `string` | `""` | no |
| `lock_table_name` | DynamoDB table used for locking | `string` | `devops-m7-tf-lock` | no |

## Outputs

| Name | Description |
|------|-------------|
| `state_bucket_name` | Name of the S3 state bucket |
| `state_bucket_arn` | ARN of the S3 state bucket |
| `lock_table_name` | Name of the DynamoDB lock table |
| `backend_config` | Ready-to-use backend values (bucket, region, table, encryption) |
