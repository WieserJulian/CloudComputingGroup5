resource "docker_image" "mariadb" {
  name         = "mariadb:10.11"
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

  wait         = true
  wait_timeout = 330

  healthcheck {
    test     = ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]
    interval = "5s"
    timeout  = "5s"
    retries  = 60
  }

  networks_advanced {
    name = docker_network.pterodactyl.id
  }

  volumes {
    volume_name    = docker_volume.db.name
    container_path = "/var/lib/mysql"
  }
}
