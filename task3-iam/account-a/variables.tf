variable "region" {
  description = "Region for the AWS provider (IAM is global)."
  type        = string
  default     = "us-east-1"
}

variable "account_a_id" {
  description = "Account A ID."
  type        = string
  default     = "000000000000"
}

variable "account_b_id" {
  description = "Account B ID."
  type        = string
  default     = "111111111111"
}

variable "group2_users" {
  description = "Console + CLI users."
  type        = list(string)
  default     = ["alice.admin", "bob.admin"]
}
