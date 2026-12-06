variable "vm_id" {
  type = number
}

variable "hostname" {
  type = string
}

variable "node_name" {
  type = string
}

variable "description" {
  type    = string
  default = "Managed by OpenTofu (non-HA LXC)"
}

variable "tags" {
  type    = list(string)
  default = ["managed", "non-ha"]
}

variable "unprivileged" {
  type    = bool
  default = true
}

variable "on_boot" {
  type    = bool
  default = true
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type    = number
  default = 2048
}

variable "datastore_id" {
  type = string
}

variable "disk_size_gb" {
  type    = number
  default = 16
}

variable "template_file_id" {
  type = string
}

variable "bridge" {
  type    = string
  default = "vmbr0"
}

variable "vlan_id" {
  type    = number
  default = 30
}

variable "ip_address" {
  type = string
}

variable "gateway" {
  type = string
}

variable "ssh_public_keys" {
  type    = list(string)
  default = []
}

output "vm_id" {
  value = proxmox_virtual_environment_container.this.vm_id
}
