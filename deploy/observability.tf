# NETWORK

resource "docker_network" "observability" {
  name   = "observability"
  driver = "bridge"

  ipam_config {
    subnet  = "172.31.0.0/24"
    gateway = "172.31.0.1"
  }
}

# PROMETHEUS

resource "docker_image" "prometheus" {
  name         = "prom/prometheus:v3.13.5"
  keep_locally = true
}

resource "docker_volume" "prometheus_data" {
  name = "prometheus-data"
}

resource "docker_container" "prometheus" {
  name    = "prometheus"
  image   = docker_image.prometheus.image_id
  restart = "unless-stopped"

  networks_advanced {
    name = docker_network.observability.id
  }

  host {
    host = "host.docker.internal"
    ip   = one(docker_network.observability.ipam_config).gateway
  }

  ports {
    internal = 9090
    external = 9090
    ip       = "100.84.24.53"
  }

  volumes {
    host_path      = abspath("${path.module}/observability/prometheus/prometheus.yml")
    container_path = "/etc/prometheus/prometheus.yml"
    read_only      = true
  }

  volumes {
    host_path      = abspath("${path.module}/observability/prometheus/rules")
    container_path = "/etc/prometheus/rules"
    read_only      = true
  }

  volumes {
    volume_name    = docker_volume.prometheus_data.name
    container_path = "/prometheus"
  }

  labels {
    label = "observability.config.sha256"
    value = sha256(jsonencode({
      for file in fileset("${path.module}/observability/prometheus", "**") :
      file => filesha256("${path.module}/observability/prometheus/${file}")
    }))
  }

}

# GRAFANA 

resource "docker_image" "grafana" {
  name         = "grafana/grafana:13.3.2"
  keep_locally = true
}

resource "docker_volume" "grafana_data" {
  name = "grafana-data"
}

resource "random_password" "grafana_admin" {
  length  = 24
  special = false
}

output "grafana_admin_password" {
  description = "Initial Grafana administrator password"
  value       = random_password.grafana_admin.result
  sensitive   = true
}

resource "docker_container" "grafana" {
  name    = "grafana"
  image   = docker_image.grafana.image_id
  restart = "unless-stopped"

  networks_advanced {
    name = docker_network.observability.id
  }

  ports {
    internal = 3000
    external = 3000
    ip       = "100.84.24.53"
  }

  env = [
    "GF_SECURITY_ADMIN_PASSWORD=${random_password.grafana_admin.result}"
  ]

  volumes {
    host_path      = abspath("${path.module}/observability/grafana/provisioning")
    container_path = "/etc/grafana/provisioning"
    read_only      = true
  }

  volumes {
    host_path      = abspath("${path.module}/observability/grafana/dashboards")
    container_path = "/var/lib/grafana/dashboards"
    read_only      = true
  }

  volumes {
    volume_name    = docker_volume.grafana_data.name
    container_path = "/var/lib/grafana"
  }
}

# cAdvisor

resource "docker_image" "cadvisor" {
  name         = "ghcr.io/google/cadvisor:v0.61.1"
  keep_locally = true
}

resource "docker_container" "cadvisor" {
  name          = "cadvisor"
  image         = docker_image.cadvisor.image_id
  restart       = "unless-stopped"
  privileged    = true
  cgroupns_mode = "host"

  networks_advanced {
    name = docker_network.observability.id
  }

  devices {
    host_path      = "/dev/kmsg"
    container_path = "/dev/kmsg"
  }

  volumes {
    host_path      = "/"
    container_path = "/rootfs"
    read_only      = true
  }

  volumes {
    host_path      = "/var/run"
    container_path = "/var/run"
    read_only      = true
  }

  volumes {
    host_path      = "/sys"
    container_path = "/sys"
    read_only      = true
  }

  volumes {
    host_path      = "/var/lib/docker"
    container_path = "/var/lib/docker"
    read_only      = true
  }

  volumes {
    host_path      = "/dev/disk"
    container_path = "/dev/disk"
    read_only      = true
  }
}


# NODE EXPORTER

resource "docker_image" "node_exporter" {
  name         = "quay.io/prometheus/node-exporter:v1.13.1"
  keep_locally = true
}

resource "docker_container" "node_exporter" {
  name         = "node_exporter"
  image        = docker_image.node_exporter.image_id
  restart      = "unless-stopped"
  network_mode = "host"
  pid_mode     = "host"

  command = [
    "--path.rootfs=/host",
    "--web.listen-address=${one(docker_network.observability.ipam_config).gateway}:9100"
  ]

  mounts {
    source    = "/"
    target    = "/host"
    type      = "bind"
    read_only = true

    bind_options {
      propagation = "rslave"
    }
  }
}