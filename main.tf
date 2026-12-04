locals {
  name = "${var.project_name}-${var.environment}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "Terraform"
    Repository  = "DevOps-Module-8-Assignment"
  }

  backend_jar = var.backend_jar_path != "" ? var.backend_jar_path : abspath("${path.root}/app/backend/target/module7-app.jar")
  frontend    = var.frontend_dist_dir != "" ? var.frontend_dist_dir : abspath("${path.root}/app/frontend/dist")

  db_secret_name = "/${local.name}/db/password"
}

# --------------------------------------------------------------- network -----

module "vpc" {
  source = "./modules/vpc"

  name                = local.name
  cidr_block          = var.vpc_cidr
  availability_zones  = var.availability_zones
  public_subnet_cidrs = var.public_subnet_cidrs
  app_subnet_cidrs    = var.app_subnet_cidrs
  db_subnet_cidrs     = var.db_subnet_cidrs
  nat_gateway_per_az  = true
  tags                = local.common_tags
}

# -------------------------------------------------------------- security -----

module "security" {
  source = "./modules/security"

  name             = local.name
  vpc_id           = module.vpc.vpc_id
  vpc_cidr_block   = module.vpc.vpc_cidr_block
  ssh_ingress_cidr = var.ssh_ingress_cidr
  app_port         = var.app_port
  db_port          = var.db_port
  tags             = local.common_tags
}

# ----------------------------------------------------------- load balancer ---

module "alb" {
  source = "./modules/alb"

  name               = local.name
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  security_group_ids = [module.security.alb_security_group_id]
  app_port           = var.app_port
  health_check_path  = "/api/health"
  certificate_arn    = var.certificate_arn
  tags               = local.common_tags
}

# ---------------------------------------------------------------- database ---

module "rds" {
  source = "./modules/rds"

  name               = local.name
  db_subnet_ids      = module.vpc.db_subnet_ids
  security_group_ids = [module.security.db_security_group_id]
  instance_class     = var.db_instance_class
  multi_az           = var.db_multi_az
  ssm_parameter_name = local.db_secret_name
  tags               = local.common_tags
}

# ----------------------------------------------------------------- compute ---

module "compute" {
  source = "./modules/compute"

  name                       = local.name
  environment                = var.environment
  aws_region                 = var.aws_region
  public_subnet_id           = module.vpc.public_subnet_ids[0]
  app_subnet_ids             = module.vpc.app_subnet_ids
  bastion_security_group_id  = module.security.bastion_security_group_id
  app_security_group_id      = module.security.app_security_group_id
  instance_type              = var.instance_type
  bastion_instance_type      = var.bastion_instance_type
  key_name                   = "${local.name}-bastion-key"
  create_key_pair            = true
  private_key_path           = "${path.root}/keys/${local.name}-bastion.pem"
  asg_min_size               = var.asg_min_size
  asg_desired_capacity       = var.asg_desired_capacity
  asg_max_size               = var.asg_max_size
  target_group_arn           = module.alb.target_group_arn
  app_port                   = var.app_port
  db_host                    = module.rds.db_address
  db_port                    = module.rds.db_port
  db_name                    = module.rds.db_name
  db_username                = module.rds.db_username
  db_password_parameter_name = module.rds.db_secret_parameter_name
  db_password_parameter_arn  = module.rds.db_secret_parameter_arn
  backend_jar_path           = local.backend_jar
  frontend_dist_dir          = local.frontend
  tags                       = local.common_tags
}
