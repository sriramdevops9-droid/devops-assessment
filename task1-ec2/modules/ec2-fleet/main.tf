locals {
  # lifecycle.prevent_destroy cannot be set per for_each key, so the single
  # variable is split into two sets that feed two resource blocks.
  protected_instances = { for k, v in var.instances : k => v if v.protected }
  standard_instances  = { for k, v in var.instances : k => v if !v.protected }

  common_tags = {
    Environment = var.environment
    Owner       = var.owner
  }
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  ami_id = coalesce(var.ami_id, data.aws_ami.al2023.id)
}

resource "aws_instance" "standard" {
  for_each = local.standard_instances

  ami                    = local.ami_id
  instance_type          = each.value.instance_type
  key_name               = each.value.key_name
  subnet_id              = var.subnet_id
  vpc_security_group_ids = var.vpc_security_group_ids

  root_block_device {
    volume_type           = each.value.volume_type
    volume_size           = each.value.volume_size
    iops                  = each.value.iops
    encrypted             = true
    delete_on_termination = true
    tags                  = merge(local.common_tags, { Name = "${each.key}-root" })
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = merge(local.common_tags, { Name = each.key })
}

resource "aws_instance" "protected" {
  for_each = local.protected_instances

  ami                     = local.ami_id
  instance_type           = each.value.instance_type
  key_name                = each.value.key_name
  subnet_id               = var.subnet_id
  vpc_security_group_ids  = var.vpc_security_group_ids
  disable_api_termination = true

  root_block_device {
    volume_type           = each.value.volume_type
    volume_size           = each.value.volume_size
    iops                  = each.value.iops
    encrypted             = true
    delete_on_termination = true
    tags                  = merge(local.common_tags, { Name = "${each.key}-root" })
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = merge(local.common_tags, { Name = each.key })

  lifecycle {
    prevent_destroy = true
  }
}
