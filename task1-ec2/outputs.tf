output "instance_ids" {
  description = "Instance name => instance ID."
  value       = module.ec2_fleet.instance_ids
}

output "instance_private_ips" {
  description = "Instance name => private IP."
  value       = module.ec2_fleet.instance_private_ips
}
