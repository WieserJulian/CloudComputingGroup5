resource "docker_image" "wings" {
  name         = "ghcr.io/pterodactyl/wings:v1.13.6"
  keep_locally = true
}

resource "docker_container" "wings" {
  name    = "wings"
  image   = docker_image.wings.image_id
  restart = "unless-stopped"
  tty     = true
  lifecycle {
    replace_triggered_by = [terraform_data.bootstrap]
  }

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
      "/run/wings",
    ])
    content {
      host_path      = volumes.value
      container_path = volumes.value
    }
  }
}

# Probe the published API from the same network path used by the Panel.
resource "terraform_data" "wings_api" {
  triggers_replace = [docker_container.wings.id, docker_container.panel.id]

  provisioner "local-exec" {
    environment = {
      PANEL = docker_container.panel.name
      FQDN  = local.fqdn
    }
    command = <<-EOT
      for attempt in $(seq 60); do
        status=$(docker exec "$PANEL" curl -s -o /dev/null -w '%%{http_code}' \
          --max-time 3 "http://$FQDN:8080/api/system")
        # A healthy Wings API rejects unauthenticated requests.
        [ "$status" = 401 ] && exit 0
        sleep 2
      done
      echo "Wings API unreachable from Panel. Check docker logs wings." >&2
      exit 1
    EOT
  }
}
