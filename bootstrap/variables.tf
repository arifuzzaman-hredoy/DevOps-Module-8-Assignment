variable "aws_region" {
  description = "AWS region used for the Terraform backend resources."
  type        = string
  default     = "ap-southeast-2"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS region identifier, for example us-east-1."
  }
}

variable "project_name" {
  description = "Project name used for tagging and resource naming."
  type        = string
  default     = "devops-m7-vpc"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.project_name))
    error_message = "project_name must be 3-32 characters, lowercase letters, digits and hyphens only."
  }
}

variable "owner" {
  description = "Owner tag value (your name or email)."
  type        = string
  default     = "arifuzzaman-hredoy"
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform state. Leave empty to derive it from the AWS account ID."
  type        = string
  default     = ""
}

variable "lock_table_name" {
  description = "DynamoDB table used for Terraform state locking."
  type        = string
  default     = "devops-m7-tf-lock"
}
