resource "docker_image" "panel" {
  name         = "ghcr.io/pterodactyl/panel:v1.15.3"
  keep_locally = true
}

locals {
  panel_env = {
    APP_URL              = var.panel_url
    APP_ENV              = "production"
    APP_ENVIRONMENT_ONLY = "false"
    APP_TIMEZONE         = "UTC"
    APP_SERVICE_AUTHOR   = var.admin_email
    CACHE_DRIVER         = "redis"
    SESSION_DRIVER       = "redis"
    QUEUE_DRIVER         = "redis"
    REDIS_HOST           = docker_container.cache.name
    DB_HOST              = docker_container.database.name
    DB_PORT              = "3306"
    DB_DATABASE          = "panel"
    DB_USERNAME          = "pterodactyl"
    DB_PASSWORD          = random_password.db.result
  }
}

resource "docker_container" "panel" {
  name    = "panel"
  image   = docker_image.panel.image_id
  restart = "unless-stopped"
  env     = [for key, value in local.panel_env : "${key}=${value}"]

  wait         = true
  wait_timeout = 330

  healthcheck {
    test     = ["CMD", "curl", "-fsS", "-o", "/dev/null", "http://localhost/"]
    interval = "5s"
    timeout  = "5s"
    retries  = 60
  }

  networks_advanced {
    name = docker_network.pterodactyl.id
  }

  host {
    host = local.fqdn
    ip   = "172.30.0.1"
  }

  ports {
    internal = 80
    external = var.panel_port
  }

  volumes {
    volume_name    = docker_volume.panel_var.name
    container_path = "/app/var"
  }

  volumes {
    volume_name    = docker_volume.panel_logs.name
    container_path = "/app/storage/logs"
  }
}
