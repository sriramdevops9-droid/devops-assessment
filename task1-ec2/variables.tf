variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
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
  description = "Subnet for all instances. Null uses the default VPC."
  type        = string
  default     = null
}

variable "vpc_security_group_ids" {
  description = "Security groups attached to every instance."
  type        = list(string)
  default     = []
}

variable "instances" {
  description = "Map of instance name => settings (see modules/ec2-fleet)."
  type = map(object({
    instance_type = string
    volume_type   = string
    volume_size   = number
    key_name      = string
    iops          = optional(number)
    protected     = optional(bool, false)
  }))
}
