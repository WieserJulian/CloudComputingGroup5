locals {
  fqdn = regex("//([^:/]+)", var.panel_url)[0]
}

# Wings runs directly on the VM, not in a container. Runs again when one of the two files changes.
resource "terraform_data" "wings" {
  depends_on       = [terraform_data.admin]
  triggers_replace = [filesha256("${path.module}/wings.sh"), filesha256("${path.module}/wings.service")]

  provisioner "local-exec" {
    command     = "bash ${path.module}/wings.sh"
    environment = { FQDN = local.fqdn }
  }
}
