resource "terraform_data" "bootstrap" {
  triggers_replace = {
    script    = filesha256("${path.module}/bootstrap.sh")
    panel     = docker_container.panel.id
    database  = docker_container.database.id
    panel_url = var.panel_url
    memory_mb = var.wings_memory_mb
    disk_mb   = var.wings_disk_mb
  }

  provisioner "local-exec" {
    working_dir = path.module
    environment = merge(local.panel_env, {
      ADMIN_PASSWORD  = random_password.admin.result
      PANEL_HOST      = local.fqdn
      WINGS_MEMORY_MB = tostring(var.wings_memory_mb)
      WINGS_DISK_MB   = tostring(var.wings_disk_mb)
    })

    # Reuse the Panel image and app key. Only the bootstrap job writes the
    # node configuration, so the web container needs no host directory.
    command = <<-EOT
      docker run --rm --network ${docker_network.pterodactyl.id} \
        --add-host "$PANEL_HOST:172.30.0.1" \
        -v ${docker_volume.panel_var.name}:/app/var:ro \
        -v "$PWD/bootstrap.sh:/bootstrap.sh:ro" \
        -v /etc/pterodactyl:/etc/pterodactyl \
        ${join(" ", [for key in keys(local.panel_env) : "-e ${key}"])} \
        -e ADMIN_PASSWORD -e PANEL_HOST -e WINGS_MEMORY_MB -e WINGS_DISK_MB \
        --entrypoint /bin/ash ${docker_image.panel.image_id} /bootstrap.sh
    EOT
  }
}
