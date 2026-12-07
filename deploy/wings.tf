resource "proxmox_virtual_environment_vm" "wings" {
  for_each  = var.nodes
  name      = each.key
  node_name = var.proxmox_node

  clone {
    vm_id = var.template_id
  }

  cpu {
    cores = 2
    type  = "host"
  }

  memory {
    dedicated = each.value.memory_mb + 1024 # room for the OS, Docker and Wings
  }

  disk {
    datastore_id = var.datastore
    interface    = "scsi0"
    size         = ceil(each.value.disk_mb / 1000) + 10 # GB, plus room for the OS and images
  }

  network_device {
    bridge = var.bridge
  }

  initialization {
    datastore_id = var.datastore

    ip_config {
      ipv4 {
        address = each.value.ip
        gateway = var.gateway
      }
    }

    user_account {
      username = "ubuntu"
      keys     = [trimspace(file(pathexpand("~/.ssh/id_ed25519.pub")))]
    }
  }
}

resource "terraform_data" "provision" {
  for_each         = var.nodes
  triggers_replace = proxmox_virtual_environment_vm.wings[each.key].id

  connection {
    host        = split("/", each.value.ip)[0]
    user        = "ubuntu"
    private_key = file(pathexpand("~/.ssh/id_ed25519"))
  }

  provisioner "remote-exec" {
    inline = [
      "set -e",
      "cloud-init status --wait || true",
      "curl -fsSL https://get.docker.com | sudo sh",
      "sudo usermod -aG docker ubuntu",
      "curl -fsSL https://tailscale.com/install.sh | sudo sh",
      "sudo tailscale up --authkey='${var.tailscale_authkey}' --hostname=${each.key}",
    ]
  }
}

locals {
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
        docker exec panel php artisan p:location:make --no-interaction --short=proxmox --long="Proxmox"
    EOT
  }
}

resource "terraform_data" "node" {
  for_each         = var.nodes
  triggers_replace = [each.value, terraform_data.provision[each.key].id]
  depends_on       = [terraform_data.location]

  provisioner "local-exec" {
    environment = {
      NAME   = each.key
      MEMORY = each.value.memory_mb
      DISK   = each.value.disk_mb
    }
    command = <<-EOT
      set -e
      ${local.sql}
      if [ -z "$(q "SELECT id FROM nodes WHERE name='$NAME'")" ]; then
        docker exec panel php artisan p:node:make --no-interaction --name="$NAME" --description="Wings VM on Proxmox" \
          --locationId="$(q 'SELECT MIN(id) FROM locations')" --fqdn="$NAME" --public=1 --scheme=http --proxy=0 \
          --maintenance=0 --maxMemory="$MEMORY" --overallocateMemory=0 --maxDisk="$DISK" --overallocateDisk=0 \
          --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
      fi
      q "UPDATE nodes SET memory=$MEMORY, disk=$DISK WHERE name='$NAME'" # artisan cannot change a node
      CONFIG=$(docker exec panel php artisan p:node:configuration "$(q "SELECT id FROM nodes WHERE name='$NAME'")")
      printf '%s\n' "$CONFIG" | ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "ubuntu@$NAME" \
        'sudo mkdir -p /etc/pterodactyl && sudo tee /etc/pterodactyl/config.yml >/dev/null'
    EOT
  }
}

resource "docker_image" "wings" {
  for_each     = var.nodes
  provider     = docker.wings[each.key]
  name         = "ghcr.io/pterodactyl/wings:v1.11.13"
  keep_locally = true
}

resource "docker_container" "wings" {
  for_each   = var.nodes
  provider   = docker.wings[each.key]
  name       = "wings"
  image      = docker_image.wings[each.key].image_id
  restart    = "unless-stopped"
  tty        = true
  depends_on = [terraform_data.node]

  env = [
    "TZ=UTC",
    "WINGS_UID=988",
    "WINGS_GID=988",
    "WINGS_USERNAME=pterodactyl",
  ]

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
