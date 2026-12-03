output "instance_ids" {
  description = "Instance name => instance ID."
  value = merge(
    { for k, v in aws_instance.standard : k => v.id },
    { for k, v in aws_instance.protected : k => v.id },
  )
}

output "instance_private_ips" {
  description = "Instance name => private IP."
  value = merge(
    { for k, v in aws_instance.standard : k => v.private_ip },
    { for k, v in aws_instance.protected : k => v.private_ip },
  )
}
