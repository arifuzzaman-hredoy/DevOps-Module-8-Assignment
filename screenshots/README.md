# Screenshot index

All images are from the live deployment described in the root README. The stack
was destroyed after capture; the state bucket and lock table remain.

| File | What it proves |
|------|----------------|
| `01-terraform-plan.png` | `terraform plan` for the full stack: 69 resources to add |
| `02-vpc-resource-map.png` | VPC console resource map: 6 subnets and 5 route tables |
| `03-target-group-healthy.png` | ALB target group: 2 healthy targets, 0 unhealthy |
| `04-app-instance-1.png` | React app via the ALB on `i-063fdec45ac14d138` (`ap-southeast-2b`) |
| `05-app-instance-2.png` | React app via the ALB on `i-0f95acb779d54356d` (`ap-southeast-2a`) |
| `06-app-details.png` | Second page with hostname, instance ID, AZ and PostgreSQL details |
| `07-state-bucket.png` | S3 state bucket with versioning enabled |
| `08-terraform-apply.png` | `terraform apply` output with every required output value |
| `09-bastion-ssh.png` | SSH through the bastion to the private app instance, HTTP 200 |
| `10-direct-ssh-denied.png` | Direct SSH from the laptop to the private IP times out |
| `11-state-lock.png` | `.tflock` object and DynamoDB lock item captured during apply |
| `12-destroy.png` | `terraform destroy` completed, no billable stack resources left |

The raw, unedited captures live in `screenshots/_raw/`, which is git-ignored.
