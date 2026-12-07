terraform {
  required_version = ">= 1.9" # provider for_each

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.66"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
}

# no host-key check: a recreated VM has a new key, and Tailscale already authenticates the peer
provider "docker" {
  alias    = "wings"
  for_each = var.nodes
  host     = "ssh://ubuntu@${each.key}"
  ssh_opts = ["-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null"]
}

provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = true # Proxmox ships a self-signed certificate
}
