variable "panel_url" {
  description = "URL the Panel is opened with in the browser (add the port if panel_port is not 80). The Wings VMs use it too"
  type        = string
  default     = "http://opentofu"
}

variable "panel_port" {
  description = "Port on the VM that serves the Panel"
  type        = number
  default     = 80
}

variable "admin_email" {
  description = "E-mail of the first admin user"
  type        = string
  default     = "admin@example.com"
}

variable "nodes" {
  description = <<-EOT
    Wings VMs. The key is the VM name, the Tailscale hostname and the node's address in the Panel.
    ip: free static address on the Proxmox bridge, only used for the first login before Tailscale is up.
    memory_mb / disk_mb: what the game servers on the node may use in total; the VM gets a bit more.
  EOT
  type = map(object({
    ip        = string
    memory_mb = number
    disk_mb   = number
  }))
  default = {
    wings1 = { ip = "10.0.0.51/24", memory_mb = 4096, disk_mb = 20000 }
    wings2 = { ip = "10.0.0.52/24", memory_mb = 4096, disk_mb = 20000 }
  }
}

variable "gateway" {
  description = "Gateway of the Proxmox bridge network"
  type        = string
  default     = "10.0.0.1"
}

variable "bridge" {
  description = "Proxmox bridge the Wings VMs are attached to"
  type        = string
  default     = "vmbr0"
}

variable "proxmox_node" {
  description = "Name of the Proxmox host that runs the Wings VMs"
  type        = string
  default     = "pve"
}

variable "template_id" {
  description = "VM id of the Ubuntu cloud-image template to clone"
  type        = number
  default     = 9000
}

variable "datastore" {
  description = "Proxmox storage for the VM disks"
  type        = string
  default     = "local-lvm"
}

variable "proxmox_endpoint" {
  description = "Proxmox API URL, e.g. https://10.0.0.2:8006/"
  type        = string
}

variable "proxmox_api_token" {
  description = "Proxmox API token, e.g. tofu@pve!tofu=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  type        = string
  sensitive   = true
}

variable "tailscale_authkey" {
  description = "Reusable Tailscale auth key. Only used when a Wings VM is created"
  type        = string
  sensitive   = true
}
