output "asg_name" {
  description = "Name of the application Auto Scaling Group."
  value       = aws_autoscaling_group.app.name
}

output "asg_arn" {
  description = "ARN of the application Auto Scaling Group."
  value       = aws_autoscaling_group.app.arn
}

output "launch_template_id" {
  description = "ID of the application launch template."
  value       = aws_launch_template.app.id
}

output "launch_template_latest_version" {
  description = "Latest version of the application launch template."
  value       = aws_launch_template.app.latest_version
}

output "app_instance_ids" {
  description = "IDs of the running application instances."
  value       = sort(data.aws_instances.app.ids)
}

output "app_private_ips" {
  description = "Map of application instance ID to private IP address."
  value       = zipmap(data.aws_instances.app.ids, data.aws_instances.app.private_ips)
}

output "bastion_instance_id" {
  description = "ID of the bastion host."
  value       = aws_instance.bastion.id
}

output "bastion_public_ip" {
  description = "Public IP address of the bastion host."
  value       = aws_instance.bastion.public_ip
}

output "bastion_public_dns" {
  description = "Public DNS name of the bastion host."
  value       = aws_instance.bastion.public_dns
}

output "bastion_private_ip" {
  description = "Private IP address of the bastion host."
  value       = aws_instance.bastion.private_ip
}

output "key_name" {
  description = "Name of the EC2 key pair used for SSH."
  value       = aws_key_pair.this.key_name
}

output "private_key_path" {
  description = "Local path of the generated SSH private key (git-ignored)."
  value       = var.create_key_pair ? local_file.private_key[0].filename : null
}

output "artifact_bucket" {
  description = "S3 bucket that holds the deployment artifacts."
  value       = aws_s3_bucket.artifacts.id
}

output "instance_profile_name" {
  description = "IAM instance profile used by the EC2 instances."
  value       = aws_iam_instance_profile.instance.name
}
