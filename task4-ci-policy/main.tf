terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "account_a_id" {
  type    = string
  default = "000000000000"
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_a_id]
}

# The ci user is created by task3-iam/account-a, which must be applied first.
data "aws_iam_user" "ci" {
  user_name = "ci"
}

resource "aws_iam_user_policy" "ci" {
  name   = "ci-pipeline-least-privilege"
  user   = data.aws_iam_user.ci.user_name
  policy = file("${path.module}/ci-policy.json")
}
