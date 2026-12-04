output "vpc_id" {
  description = "ID of the VPC."
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC."
  value       = module.vpc.vpc_cidr_block
}

output "subnet_ids_by_tier" {
  description = "Subnet IDs grouped by tier and Availability Zone."
  value = {
    public = module.vpc.public_subnet_ids_by_az
    app    = module.vpc.app_subnet_ids_by_az
    db     = module.vpc.db_subnet_ids_by_az
  }
}

output "route_table_ids" {
  description = "Route table IDs per tier."
  value = {
    public = module.vpc.public_route_table_id
    app    = module.vpc.app_route_table_ids
    db     = module.vpc.db_route_table_id
  }
}

output "nat_gateway_public_ips" {
  description = "Public IPs of the NAT gateways."
  value       = module.vpc.nat_public_ips
}

output "availability_zones" {
  description = "Availability Zones in use."
  value       = module.vpc.availability_zones
}

output "alb_dns_name" {
  description = "Public DNS name of the Application Load Balancer."
  value       = module.alb.alb_dns_name
}

output "alb_url" {
  description = "Convenience URL for the application entry point."
  value       = "http://${module.alb.alb_dns_name}"
}

output "target_group_arn" {
  description = "ARN of the application target group."
  value       = module.alb.target_group_arn
}

output "asg_name" {
  description = "Name of the application Auto Scaling Group."
  value       = module.compute.asg_name
}

output "app_instance_ids" {
  description = "Running application instance IDs."
  value       = module.compute.app_instance_ids
}

output "app_private_ips" {
  description = "Private IP addresses of the application instances (instance ID => private IP)."
  value       = module.compute.app_private_ips
}

output "bastion_public_ip" {
  description = "Public IP of the bastion host."
  value       = module.compute.bastion_public_ip
}

output "bastion_ssh_command" {
  description = "SSH command for the bastion (requires the generated private key)."
  value       = "ssh -i keys/${local.name}-bastion.pem ec2-user@${module.compute.bastion_public_ip}"
}

output "db_endpoint" {
  description = "PostgreSQL connection endpoint (host:port)."
  value       = module.rds.db_endpoint
}

output "db_name" {
  description = "Application database name."
  value       = module.rds.db_name
}

output "db_username" {
  description = "Database master username."
  value       = module.rds.db_username
}

output "db_password" {
  description = "Generated database password (sensitive). Prefer reading it from SSM Parameter Store."
  value       = module.rds.db_password
  sensitive   = true
}

output "db_secret_parameter_name" {
  description = "SSM SecureString parameter that holds the database password."
  value       = module.rds.db_secret_parameter_name
}

output "ssh_private_key_path" {
  description = "Local path of the generated SSH private key (never committed)."
  value       = module.compute.private_key_path
}

output "artifact_bucket_name" {
  description = "S3 bucket that stores the deployment artifacts."
  value       = module.compute.artifact_bucket
}
