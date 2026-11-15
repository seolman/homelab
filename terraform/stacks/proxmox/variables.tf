variable "ve_endpoint" {
  description = "Proxmox VE API endpoint URL"
  type        = string
}

variable "ve_api_token" {
  description = "Proxmox VE API token"
  type        = string
  sensitive   = true
}

variable "ve_insecure" {
  description = "Skip TLS verification for Proxmox VE API"
  type        = bool
  default     = true
}
