variable "vm_id" {
  type = number
}

variable "name" {
  type = string
}

variable "node_name" {
  type = string
}

variable "description" {
  type    = string
  default = "Managed by OpenTofu (seolman/homelab)"
}

variable "tags" {
  type    = list(string)
  default = ["managed"]
}

variable "on_boot" {
  type    = bool
  default = true
}

variable "startup_order" {
  type    = number
  default = 10
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type    = number
  default = 2048
}

variable "uefi" {
  type    = bool
  default = true
}

variable "qemu_agent" {
  type    = bool
  default = true
}

variable "datastore_id" {
  type        = string
  description = "Phase 1에서는 local-lvm, Phase 2 이후 TrueNAS 10G SSD 풀(truenas-ssd-ha)"
}

variable "disk_size_gb" {
  type    = number
  default = 32
}

variable "network_devices" {
  type = list(object({
    bridge  = string
    vlan_id = optional(number)
  }))
  default = [{ bridge = "vmbr0", vlan_id = 30 }]
}

variable "pcie_mapping" {
  type        = string
  default     = null
  description = "Proxmox Resource Mapping 이름 (예: pve-ai의 r9700 GPU)"
}

variable "ip_address" {
  type    = string
  default = null
}

variable "gateway" {
  type    = string
  default = null
}

variable "ssh_user" {
  type    = string
  default = "ubuntu"
}

variable "ssh_public_keys" {
  type    = list(string)
  default = []
}

output "vm_id" {
  value = proxmox_virtual_environment_vm.this.vm_id
}
