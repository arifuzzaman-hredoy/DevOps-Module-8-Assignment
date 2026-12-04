variable "name" {
  description = "Prefix used for compute resource names."
  type        = string
}

variable "environment" {
  description = "Environment name injected into the application."
  type        = string
}

variable "aws_region" {
  description = "Region used by the AWS CLI running on the instances."
  type        = string
}

variable "public_subnet_id" {
  description = "Public subnet that hosts the bastion."
  type        = string
}

variable "app_subnet_ids" {
  description = "Private application subnets for the Auto Scaling Group."
  type        = list(string)

  validation {
    condition     = length(var.app_subnet_ids) >= 2
    error_message = "The application tier must span at least two private subnets."
  }
}

variable "bastion_security_group_id" {
  description = "Security group for the bastion."
  type        = string
}

variable "app_security_group_id" {
  description = "Security group for the application instances."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the application tier."
  type        = string
  default     = "t3.micro"
}

variable "bastion_instance_type" {
  description = "EC2 instance type for the bastion."
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "Name of the EC2 key pair used for SSH."
  type        = string
}

variable "create_key_pair" {
  description = "Generate a new key pair with Terraform (true) or use an existing public key (false)."
  type        = bool
  default     = true
}

variable "existing_public_key" {
  description = "Existing SSH public key, required when create_key_pair is false."
  type        = string
  default     = ""
}

variable "private_key_path" {
  description = "Local path where the generated private key is written. This file is git-ignored."
  type        = string
}

variable "asg_min_size" {
  description = "Minimum number of application instances."
  type        = number
  default     = 2

  validation {
    condition     = var.asg_min_size >= 2
    error_message = "asg_min_size must be at least 2 to stay available across two AZs."
  }
}

variable "asg_desired_capacity" {
  description = "Desired number of application instances."
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum number of application instances."
  type        = number
  default     = 4
}

variable "target_group_arn" {
  description = "Target group the Auto Scaling Group registers its instances with."
  type        = string
}

variable "app_port" {
  description = "Port nginx listens on inside the application instances."
  type        = number
  default     = 80
}

variable "db_host" {
  description = "Database hostname."
  type        = string
}

variable "db_port" {
  description = "Database port."
  type        = number
  default     = 5432
}

variable "db_name" {
  description = "Application database name."
  type        = string
}

variable "db_username" {
  description = "Database username."
  type        = string
}

variable "db_password_parameter_name" {
  description = "SSM SecureString parameter holding the database password."
  type        = string
}

variable "db_password_parameter_arn" {
  description = "ARN of the SSM SecureString parameter, used for least-privilege IAM."
  type        = string
}

variable "backend_jar_path" {
  description = "Local path to the built Spring Boot jar that is uploaded to S3."
  type        = string

  validation {
    condition     = can(fileexists(var.backend_jar_path)) && endswith(var.backend_jar_path, ".jar")
    error_message = "backend_jar_path must point to an existing .jar file. Run scripts/build-app.sh first."
  }
}

variable "frontend_dist_dir" {
  description = "Local directory containing the built React assets."
  type        = string

  validation {
    condition     = can(fileset(var.frontend_dist_dir, "index.html")) && length(toset(fileset(var.frontend_dist_dir, "index.html"))) > 0
    error_message = "frontend_dist_dir must contain a built index.html. Run scripts/build-app.sh first."
  }
}

variable "tags" {
  description = "Additional tags merged into every resource."
  type        = map(string)
  default     = {}
}
