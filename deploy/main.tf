resource "random_password" "db" {
  length  = 32
  special = false
}

resource "random_password" "db_root" {
  length  = 32
  special = false
}

resource "random_password" "admin" {
  length      = 24
  special     = false
  min_upper   = 1
  min_lower   = 1
  min_numeric = 1
}

locals {
  settings = {
    PANEL_URL       = var.panel_url
    PANEL_HOST      = regex("^http://([a-zA-Z0-9.-]+)(?::[0-9]+)?/?$", var.panel_url)[0]
    PANEL_PORT      = tostring(var.panel_port)
    ADMIN_EMAIL     = var.admin_email
    WINGS_MEMORY_MB = tostring(var.wings_memory_mb)
    WINGS_DISK_MB   = tostring(var.wings_disk_mb)
  }
}

# Keep the teardown hook independent of rollout triggers. A normal update
# must never remove the volumes containing the database and application key.
resource "terraform_data" "stack" {
  depends_on = [random_password.db, random_password.db_root, random_password.admin]

  provisioner "local-exec" {
    when        = destroy
    working_dir = path.module
    command     = "docker compose -f docker-compose.yml down --volumes"

    # Compose interpolates the file even for down. No credentials are needed.
    environment = {
      DB_PASSWORD      = "unused"
      DB_ROOT_PASSWORD = "unused"
      ADMIN_PASSWORD   = "unused"
    }
  }
}

resource "terraform_data" "deploy" {
  depends_on = [terraform_data.stack]

  triggers_replace = {
    settings  = local.settings
    compose   = filesha256("${path.module}/docker-compose.yml")
    bootstrap = filesha256("${path.module}/bootstrap.sh")
  }

  lifecycle {
    replace_triggered_by = [random_password.db, random_password.db_root, random_password.admin]
  }

  provisioner "local-exec" {
    working_dir = path.module
    environment = merge(local.settings, {
      DB_PASSWORD      = random_password.db.result
      DB_ROOT_PASSWORD = random_password.db_root.result
      ADMIN_PASSWORD   = random_password.admin.result
    })

    command = <<-EOT
      set -eu
      compose() { docker compose -f docker-compose.yml "$@"; }
      compose config --quiet
      compose up -d
      # An unauthenticated request must reach the protected Wings API.
      for attempt in $(seq 60); do
        status=$(compose exec -T panel curl -s -o /dev/null -w '%%{http_code}' \
          --max-time 3 "http://$PANEL_HOST:8080/api/system" || true)
        [ "$status" = 401 ] && exit 0
        sleep 2
      done
      exit 1
    EOT
  }
}
