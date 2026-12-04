variable "aws_region" {
  description = "AWS region that hosts the whole environment."
  type        = string
  default     = "ap-southeast-2"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS region identifier such as ap-southeast-2."
  }
}

variable "project_name" {
  description = "Short project identifier used for naming and tagging."
  type        = string
  default     = "devops-m7"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.project_name))
    error_message = "project_name must be 3-21 characters: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Deployment environment (for example prod or staging). Kept short because AWS names have length limits."
  type        = string
  default     = "prod"

  validation {
    condition     = can(regex("^[a-z]{2,8}$", var.environment))
    error_message = "environment must be 2-8 lowercase letters, for example prod or staging."
  }
}

variable "owner" {
  description = "Owner tag value."
  type        = string
  default     = "arifuzzaman-hredoy"
}

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR such as 10.20.0.0/16."
  }

  validation {
    condition     = tonumber(split("/", var.vpc_cidr)[1]) <= 20
    error_message = "vpc_cidr must be /20 or larger to hold six /24 subnets."
  }
}

variable "availability_zones" {
  description = "Two Availability Zones used by every tier."
  type        = list(string)
  default     = ["ap-southeast-2a", "ap-southeast-2b"]

  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2
    error_message = "Provide exactly two distinct Availability Zones."
  }
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs, one per AZ."
  type        = list(string)
  default     = ["10.20.0.0/24", "10.20.1.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) == 2
    error_message = "public_subnet_cidrs must contain exactly two CIDRs."
  }
}

variable "app_subnet_cidrs" {
  description = "Private application subnet CIDRs, one per AZ."
  type        = list(string)
  default     = ["10.20.10.0/24", "10.20.11.0/24"]

  validation {
    condition     = length(var.app_subnet_cidrs) == 2
    error_message = "app_subnet_cidrs must contain exactly two CIDRs."
  }
}

variable "db_subnet_cidrs" {
  description = "Private database subnet CIDRs, one per AZ."
  type        = list(string)
  default     = ["10.20.20.0/24", "10.20.21.0/24"]

  validation {
    condition     = length(var.db_subnet_cidrs) == 2
    error_message = "db_subnet_cidrs must contain exactly two CIDRs."
  }
}

variable "ssh_ingress_cidr" {
  description = "Your own public IP in CIDR form. This is the only source allowed to SSH to the bastion."
  type        = string

  validation {
    condition     = can(cidrhost(var.ssh_ingress_cidr, 0)) && var.ssh_ingress_cidr != "0.0.0.0/0"
    error_message = "ssh_ingress_cidr must be a valid CIDR such as 203.0.113.10/32 and must never be 0.0.0.0/0."
  }
}

variable "app_port" {
  description = "Port the ALB forwards to and nginx listens on."
  type        = number
  default     = 80
}

variable "db_port" {
  description = "PostgreSQL port."
  type        = number
  default     = 5432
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

variable "asg_min_size" {
  description = "Minimum application instances."
  type        = number
  default     = 2

  validation {
    condition     = var.asg_min_size >= 2
    error_message = "asg_min_size must be at least 2 for high availability."
  }
}

variable "asg_desired_capacity" {
  description = "Desired application instances."
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum application instances."
  type        = number
  default     = 4
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t3.micro"
}

variable "db_multi_az" {
  description = "Run RDS with a standby in the second AZ."
  type        = bool
  default     = false
}

variable "certificate_arn" {
  description = "Optional ACM certificate ARN to enable the HTTPS listener and HTTP-to-HTTPS redirect."
  type        = string
  default     = ""
}

variable "backend_jar_path" {
  description = "Optional override for the built Spring Boot jar path."
  type        = string
  default     = ""
}

variable "frontend_dist_dir" {
  description = "Optional override for the built React directory."
  type        = string
  default     = ""
}
