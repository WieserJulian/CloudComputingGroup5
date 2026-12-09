locals {
  fqdn = regex("//([^:/]+)", var.panel_url)[0]

  # the password is read inside the container, so it never shows in a log
  sql = <<-EOT
    q() { docker exec database sh -c 'mariadb -N -upterodactyl -p"$MYSQL_PASSWORD" panel -e "$1"' sh "$1"; }
  EOT
}

resource "terraform_data" "location" {
  depends_on = [terraform_data.admin]

  provisioner "local-exec" {
    command = <<-EOT
      set -e
      ${local.sql}
      [ "$(q 'SELECT COUNT(*) FROM locations')" != 0 ] ||
        docker exec panel php artisan p:location:make --no-interaction --short=local --long="OpenTofu VM"
    EOT
  }
}

resource "docker_image" "wings" {
  name         = "ghcr.io/pterodactyl/wings:v1.11.13"
  keep_locally = true
}

resource "terraform_data" "node" {
  triggers_replace = [var.wings_memory_mb, var.wings_disk_mb, local.fqdn]
  depends_on       = [terraform_data.location]

  provisioner "local-exec" {
    environment = {
      NAME   = local.fqdn
      MEMORY = var.wings_memory_mb
      DISK   = var.wings_disk_mb
      IMAGE  = docker_image.redis.image_id
    }
    command = <<-EOT
      set -e
      ${local.sql}
      if [ -z "$(q "SELECT id FROM nodes WHERE name='$NAME'")" ]; then
        docker exec panel php artisan p:node:make --no-interaction --name="$NAME" --description="Wings on the OpenTofu VM" \
          --locationId="$(q 'SELECT MIN(id) FROM locations')" --fqdn="$NAME" --public=1 --scheme=http --proxy=0 \
          --maintenance=0 --maxMemory="$MEMORY" --overallocateMemory=0 --maxDisk="$DISK" --overallocateDisk=0 \
          --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
      fi
      q "UPDATE nodes SET memory=$MEMORY, disk=$DISK WHERE name='$NAME'" # artisan cannot change a node
      CONFIG=$(docker exec panel php artisan p:node:configuration "$(q "SELECT id FROM nodes WHERE name='$NAME'")")
      # write /etc/pterodactyl on the host through a container: needs only the docker group, no sudo
      printf '%s\n' "$CONFIG" | docker run --rm -i -v /etc/pterodactyl:/etc/pterodactyl --entrypoint sh "$IMAGE" \
        -c 'cat > /etc/pterodactyl/config.yml'
    EOT
  }
}

resource "docker_container" "wings" {
  name       = "wings"
  image      = docker_image.wings.image_id
  restart    = "unless-stopped"
  tty        = true
  depends_on = [terraform_data.node]

  env = [
    "TZ=UTC",
    "WINGS_UID=988",
    "WINGS_GID=988",
    "WINGS_USERNAME=pterodactyl",
  ]

  networks_advanced {
    name = docker_network.pterodactyl.id
  }

  host {
    host = local.fqdn
    ip   = "172.30.0.1"
  }

  ports {
    internal = 8080
    external = 8080
  }

  ports {
    internal = 2022
    external = 2022
  }

  dynamic "volumes" {
    for_each = toset([
      "/etc/pterodactyl",
      "/var/run/docker.sock",
      "/var/lib/docker/containers",
      "/var/lib/pterodactyl",
      "/var/log/pterodactyl",
      "/tmp/pterodactyl",
    ])
    content {
      host_path      = volumes.value
      container_path = volumes.value
    }
  }
}
