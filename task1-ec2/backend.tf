# Task 2: remote state. Create the bucket/table first with ../task2-remote-state/bootstrap.
# Backend blocks cannot use variables, so these values must match the bootstrap outputs.
terraform {
  backend "s3" {
    bucket         = "devops-assessment-tfstate"
    key            = "task1-ec2/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "devops-assessment-tflock"
    encrypt        = true
  }
}
