variable "instances" {
  description = "Map of instance name => settings. One aws_instance is created per entry."
  type = map(object({
    instance_type = string
    volume_type   = string
    volume_size   = number
    key_name      = string
    iops          = optional(number)
    protected     = optional(bool, false)
  }))

  validation {
    condition     = length([for v in values(var.instances) : v if v.protected]) == 1
    error_message = "Exactly one instance must be marked protected = true."
  }

  validation {
    condition     = anytrue([for v in values(var.instances) : contains(["io1", "io2"], v.volume_type)])
    error_message = "At least one instance must use an io1 or io2 root volume."
  }

  validation {
    condition     = alltrue([for v in values(var.instances) : v.iops != null if contains(["io1", "io2"], v.volume_type)])
    error_message = "iops must be set for io1/io2 volumes."
  }

  validation {
    condition     = alltrue([for v in values(var.instances) : contains(["gp2", "gp3", "io1", "io2", "standard"], v.volume_type)])
    error_message = "volume_type must be one of gp2, gp3, io1, io2, standard (st1/sc1 cannot be root volumes)."
  }
}

variable "environment" {
  description = "Value of the Environment tag."
  type        = string
}

variable "owner" {
  description = "Value of the Owner tag."
  type        = string
}

variable "subnet_id" {
  description = "Subnet for all instances. Null uses the default VPC's default subnet."
  type        = string
  default     = null
}

variable "vpc_security_group_ids" {
  description = "Security groups attached to every instance. Empty uses the VPC default group."
  type        = list(string)
  default     = []
}

variable "ami_id" {
  description = "AMI override. Null resolves the latest Amazon Linux 2023 x86_64 image."
  type        = string
  default     = null
}
