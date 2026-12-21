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
  fqdn = regex("^http://([a-zA-Z0-9.-]+)(?::[0-9]+)?/?$", var.panel_url)[0]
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
