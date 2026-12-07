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


resource "docker_network" "pterodactyl" {
  name = "pterodactyl"

  ipam_config {
    subnet  = "172.30.0.0/24"
    gateway = "172.30.0.1" # must be set, otherwise every plan wants to replace the network
  }
}

resource "docker_volume" "db" {
  name = "pterodactyl-db"
}

resource "docker_volume" "panel_var" {
  name = "pterodactyl-panel-var"
}

resource "docker_volume" "panel_logs" {
  name = "pterodactyl-panel-logs"
}

resource "docker_image" "mariadb" {
  name         = "mariadb:10.11"
  keep_locally = true
}

resource "docker_image" "redis" {
  name         = "redis:7-alpine"
  keep_locally = true
}

resource "docker_image" "panel" {
  name         = "ghcr.io/pterodactyl/panel:v1.11.11"
  keep_locally = true
}

resource "docker_container" "database" {
  name    = "database"
  image   = docker_image.mariadb.image_id
  restart = "unless-stopped"

  env = [
    "MYSQL_DATABASE=panel",
    "MYSQL_USER=pterodactyl",
    "MYSQL_PASSWORD=${random_password.db.result}",
    "MYSQL_ROOT_PASSWORD=${random_password.db_root.result}",
  ]

  networks_advanced {
    name = docker_network.pterodactyl.id
  }

  volumes {
    volume_name    = docker_volume.db.name
    container_path = "/var/lib/mysql"
  }
}

resource "docker_container" "cache" {
  name    = "cache"
  image   = docker_image.redis.image_id
  restart = "unless-stopped"

  networks_advanced {
    name = docker_network.pterodactyl.id
  }
}

resource "docker_container" "panel" {
  name       = "panel"
  image      = docker_image.panel.image_id
  restart    = "unless-stopped"
  depends_on = [docker_container.database, docker_container.cache]

  env = [
    "APP_URL=${var.panel_url}",
    "APP_ENV=production",
    "APP_ENVIRONMENT_ONLY=false",
    "APP_TIMEZONE=UTC",
    "APP_SERVICE_AUTHOR=${var.admin_email}",
    "CACHE_DRIVER=redis",
    "SESSION_DRIVER=redis",
    "QUEUE_DRIVER=redis",
    "REDIS_HOST=cache",
    "DB_HOST=database",
    "DB_PORT=3306",
    "DB_PASSWORD=${random_password.db.result}",
  ]

  networks_advanced {
    name = docker_network.pterodactyl.id
  }

  host {
    host = var.node_fqdn
    ip   = "host-gateway"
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

resource "terraform_data" "admin" {
  depends_on = [docker_container.panel]

  provisioner "local-exec" {
    environment = {
      EMAIL    = var.admin_email
      PASSWORD = random_password.admin.result
    }
    command = <<-EOT
      for i in $(seq 60); do
        docker exec panel php artisan p:user:make --no-interaction --admin=1 --username=admin \
          --name-first=Admin --name-last=Admin --email="$EMAIL" --password="$PASSWORD" && exit 0
        sleep 5
      done
      exit 1
    EOT
  }
}
