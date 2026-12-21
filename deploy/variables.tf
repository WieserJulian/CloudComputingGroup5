variable "panel_url" {
  description = "URL the Panel is opened with in the browser"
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

variable "wings_memory_mb" {
  description = "Memory all game servers on this VM may use in total"
  type        = number
  default     = 4096
}

variable "wings_disk_mb" {
  description = "Disk all game servers on this VM may use in total"
  type        = number
  default     = 20000
}
