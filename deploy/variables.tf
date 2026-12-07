variable "panel_url" {
  description = "URL the Panel is opened with in the browser (add the port if panel_port is not 80)"
  type        = string
  default     = "http://opentofu"
}

variable "panel_port" {
  description = "Port on the VM that serves the Panel"
  type        = number
  default     = 80
}

variable "node_fqdn" {
  description = "Name under which browsers reach this VM. Wings listens there on port 8080 (API) and 2022 (SFTP)"
  type        = string
  default     = "opentofu"
}

variable "node_memory_mb" {
  description = "Memory the game servers on this VM may use in total"
  type        = number
  default     = 1024
}

variable "node_disk_mb" {
  description = "Disk space the game servers on this VM may use in total"
  type        = number
  default     = 5000
}

variable "admin_email" {
  description = "E-mail of the first admin user"
  type        = string
  default     = "admin@example.com"
}
