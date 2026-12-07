resource "terraform_data" "node" {
  depends_on = [terraform_data.admin]

  provisioner "local-exec" {
    command = <<-EOT
      set -e
      mkdir -p ${local.wings_dir}
      docker exec panel php artisan p:location:make --no-interaction --short=local --long="Runner VM"
      docker exec panel php artisan p:node:make --no-interaction --name=local --description="Runner VM" --locationId=1 --fqdn=${var.node_fqdn} --public=1 --scheme=http --proxy=0 --maintenance=0 --maxMemory=${var.node_memory_mb} --overallocateMemory=0 --maxDisk=${var.node_disk_mb} --overallocateDisk=0         --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
      docker exec panel php artisan p:node:configuration 1 > ${local.wings_dir}/config.yml
    EOT
  }
}

locals {
  wings_dir = pathexpand("~/wings")
}

resource "docker_image" "wings" {
  name         = "ghcr.io/pterodactyl/wings:v1.11.13"
  keep_locally = true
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

  host {
    host = var.node_fqdn
    ip   = "host-gateway"
  }

  ports {
    internal = 8080
    external = 8080
  }

  ports {
    internal = 2022
    external = 2022
  }

  volumes {
    host_path      = local.wings_dir
    container_path = "/etc/pterodactyl"
  }

  dynamic "volumes" {
    for_each = toset([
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
