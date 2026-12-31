resource "docker_image" "redis" {
  name         = "redis:7-alpine"
  keep_locally = true
}

resource "docker_container" "cache" {
  name    = "cache"
  image   = docker_image.redis.image_id
  restart = "unless-stopped"

  wait         = true
  wait_timeout = 130

  healthcheck {
    test     = ["CMD", "redis-cli", "ping"]
    interval = "5s"
    timeout  = "5s"
    retries  = 20
  }

  networks_advanced {
    name = docker_network.pterodactyl.id
  }
}
