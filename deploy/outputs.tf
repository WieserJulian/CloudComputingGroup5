output "panel_url" {
  value = var.panel_url
}

output "admin_password" {
  description = "Login is the user 'admin'. Show it with: tofu output -raw admin_password"
  value       = random_password.admin.result
  sensitive   = true
}
