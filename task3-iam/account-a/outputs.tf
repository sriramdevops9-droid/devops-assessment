output "role_a_arn" {
  value = aws_iam_role.role_a.arn
}

output "role_b_arn" {
  value = aws_iam_role.role_b.arn
}

output "group2_initial_passwords" {
  description = "One-time console passwords (reset required at first sign-in)."
  sensitive   = true
  value       = { for k, v in aws_iam_user_login_profile.group2 : k => v.password }
}
