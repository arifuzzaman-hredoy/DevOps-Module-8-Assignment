data "aws_caller_identity" "current" {}

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-6.1-x86_64"
}

locals {
  tags = merge(var.tags, {
    Module = "compute"
  })

  artifact_bucket = "${var.name}-artifacts-${random_id.bucket.hex}"
  app_tags = merge(local.tags, {
    Name = "${var.name}-app"
    Tier = "app"
  })
  bastion_tags = merge(local.tags, {
    Name = "${var.name}-bastion"
    Tier = "public"
  })

  frontend_files = fileset(var.frontend_dist_dir, "**")

  content_types = {
    ".html"  = "text/html"
    ".js"    = "text/javascript"
    ".mjs"   = "text/javascript"
    ".css"   = "text/css"
    ".json"  = "application/json"
    ".svg"   = "image/svg+xml"
    ".png"   = "image/png"
    ".ico"   = "image/x-icon"
    ".txt"   = "text/plain"
    ".woff"  = "font/woff"
    ".woff2" = "font/woff2"
  }
}

# ------------------------------------------------------- application files ---

resource "random_id" "bucket" {
  byte_length = 4
}

resource "aws_s3_bucket" "artifacts" {
  bucket        = local.artifact_bucket
  force_destroy = true

  tags = merge(local.tags, {
    Name    = local.artifact_bucket
    Purpose = "application-artifacts"
  })
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_object" "backend" {
  bucket      = aws_s3_bucket.artifacts.id
  key         = "backend/app.jar"
  source      = var.backend_jar_path
  source_hash = filemd5(var.backend_jar_path)

  tags = local.tags
}

resource "aws_s3_object" "frontend" {
  for_each = local.frontend_files

  bucket       = aws_s3_bucket.artifacts.id
  key          = "frontend/${each.value}"
  source       = "${var.frontend_dist_dir}/${each.value}"
  source_hash  = filemd5("${var.frontend_dist_dir}/${each.value}")
  content_type = lookup(local.content_types, try(regex("\\.[^.]+$", each.value), ""), "application/octet-stream")

  tags = local.tags
}

# --------------------------------------------------------------- IAM role ----

data "aws_iam_policy_document" "instance_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "instance" {
  statement {
    sid     = "ReadApplicationArtifacts"
    actions = ["s3:GetObject", "s3:ListBucket"]

    resources = [
      aws_s3_bucket.artifacts.arn,
      "${aws_s3_bucket.artifacts.arn}/*",
    ]
  }

  statement {
    sid       = "ReadDatabasePassword"
    actions   = ["ssm:GetParameter"]
    resources = [var.db_password_parameter_arn]
  }

  statement {
    sid       = "DecryptDatabasePassword"
    actions   = ["kms:Decrypt"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = "${var.name}-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.instance_assume.json

  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "instance" {
  name   = "${var.name}-ec2-inline"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.instance.json
}

resource "aws_iam_instance_profile" "instance" {
  name = "${var.name}-ec2-profile"
  role = aws_iam_role.instance.name

  tags = local.tags
}

# -------------------------------------------------------------- key pair -----

resource "tls_private_key" "bastion" {
  count = var.create_key_pair ? 1 : 0

  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "this" {
  key_name   = var.key_name
  public_key = var.create_key_pair ? tls_private_key.bastion[0].public_key_openssh : var.existing_public_key

  tags = local.tags
}

resource "local_file" "private_key" {
  count = var.create_key_pair ? 1 : 0

  filename             = var.private_key_path
  content              = tls_private_key.bastion[0].private_key_pem
  file_permission      = "0600"
  directory_permission = "0700"
}

# --------------------------------------------------------- bastion host ------

resource "aws_instance" "bastion" {
  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = var.bastion_instance_type
  subnet_id                   = var.public_subnet_id
  key_name                    = aws_key_pair.this.key_name
  vpc_security_group_ids      = [var.bastion_security_group_id]
  iam_instance_profile        = aws_iam_instance_profile.instance.name
  associate_public_ip_address = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail
    dnf install -y tar jq
    systemctl enable --now sshd
    echo "Bastion ready" > /etc/motd
  EOF

  tags = local.bastion_tags
}

# ----------------------------------------------------- application tier ------

resource "aws_launch_template" "app" {
  name_prefix   = "${var.name}-app-"
  description   = "React + Spring Boot application instance for ${var.name}"
  image_id      = data.aws_ssm_parameter.al2023.value
  instance_type = var.instance_type
  key_name      = aws_key_pair.this.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.instance.name
  }

  vpc_security_group_ids = [var.app_security_group_id]

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 20
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  user_data = base64encode(templatefile("${path.module}/templates/user_data.sh.tpl", {
    aws_region                 = var.aws_region
    environment                = var.environment
    artifact_bucket            = aws_s3_bucket.artifacts.id
    db_host                    = var.db_host
    db_port                    = var.db_port
    db_name                    = var.db_name
    db_username                = var.db_username
    db_password_parameter_name = var.db_password_parameter_name
    app_port                   = var.app_port
  }))

  tag_specifications {
    resource_type = "instance"
    tags          = local.app_tags
  }

  tag_specifications {
    resource_type = "volume"
    tags          = local.app_tags
  }

  tags = local.tags

  depends_on = [
    aws_s3_object.backend,
    aws_s3_object.frontend,
  ]
}

resource "aws_autoscaling_group" "app" {
  name                = "${var.name}-app-asg"
  vpc_zone_identifier = var.app_subnet_ids

  min_size         = var.asg_min_size
  desired_capacity = var.asg_desired_capacity
  max_size         = var.asg_max_size

  health_check_type         = "ELB"
  health_check_grace_period = 300
  default_cooldown          = 60
  termination_policies      = ["OldestLaunchTemplate", "Default"]

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  dynamic "tag" {
    for_each = local.app_tags

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 120
    }
  }

  depends_on = [aws_iam_instance_profile.instance]
}

# Attach the target group separately. Some AWS Organizations SCPs deny the
# Auto Scaling service-linked role's ELB validation during ASG creation; this
# resource still registers the ASG with the target group.
resource "aws_autoscaling_attachment" "app" {
  autoscaling_group_name = aws_autoscaling_group.app.id
  lb_target_group_arn    = var.target_group_arn
}

# ------------------------------------------------------- instance lookups ----

data "aws_instances" "app" {
  filter {
    name   = "tag:aws:autoscaling:groupName"
    values = [aws_autoscaling_group.app.name]
  }

  filter {
    name   = "instance-state-name"
    values = ["running"]
  }

  depends_on = [aws_autoscaling_group.app]
}
