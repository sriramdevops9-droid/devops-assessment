terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_b_id]
}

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

variable "bucket_name" {
  description = "The single S3 bucket roleC may use."
  type        = string
  default     = "account-b-shared-bucket"
}

# Trust only roleB, not the whole Account A. Account A's stack must be applied
# first: IAM rejects a role-ARN principal that does not exist yet.
data "aws_iam_policy_document" "role_c_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_a_id}:role/roleB"]
    }
  }
}

resource "aws_iam_role" "role_c" {
  name               = "roleC"
  description        = "Full access to one S3 bucket; assumable only by roleB in Account A"
  assume_role_policy = data.aws_iam_policy_document.role_c_trust.json
}

data "aws_iam_policy_document" "role_c_s3" {
  statement {
    sid       = "BucketLevel"
    actions   = ["s3:*"]
    resources = ["arn:aws:s3:::${var.bucket_name}"]
  }

  statement {
    sid       = "ObjectLevel"
    actions   = ["s3:*"]
    resources = ["arn:aws:s3:::${var.bucket_name}/*"]
  }
}

resource "aws_iam_role_policy" "role_c_s3" {
  name   = "roleC-s3-access"
  role   = aws_iam_role.role_c.id
  policy = data.aws_iam_policy_document.role_c_s3.json
}

output "role_c_arn" {
  value = aws_iam_role.role_c.arn
}
