region      = "us-east-1"
environment = "dev"
owner       = "sriram"

# subnet_id              = "subnet-0123456789abcdef0"
# vpc_security_group_ids = ["sg-0123456789abcdef0"]

# Key pairs must already exist in the region (see README for the create-key-pair commands).
instances = {
  "web-01" = {
    instance_type = "t3.micro"
    volume_type   = "gp3"
    volume_size   = 10
    key_name      = "assessment-web"
  }
  "app-01" = {
    instance_type = "t3.small"
    volume_type   = "gp2"
    volume_size   = 20
    key_name      = "assessment-app"
  }
  "db-01" = {
    instance_type = "t3.medium"
    volume_type   = "io2"
    volume_size   = 50
    iops          = 3000
    key_name      = "assessment-db"
    protected     = true
  }
  "cache-01" = {
    instance_type = "t3a.small"
    volume_type   = "io1"
    volume_size   = 20
    iops          = 1000
    key_name      = "assessment-cache"
  }
  "batch-01" = {
    instance_type = "t3a.medium"
    volume_type   = "standard"
    volume_size   = 30
    key_name      = "assessment-batch"
  }
}
