terraform {
  required_version = ">= 1.7.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.111"
    }
  }
}

resource "proxmox_virtual_environment_vm" "this" {
  vm_id       = var.vm_id
  name        = var.name
  node_name   = var.node_name
  description = var.description
  tags        = var.tags
  on_boot     = var.on_boot

  startup {
    order = var.startup_order
  }

  cpu {
    cores = var.cores
    type  = "host"
  }

  memory {
    dedicated = var.memory_mb
  }

  machine       = var.pcie_mapping != null ? "q35" : "pc"
  bios          = var.uefi ? "ovmf" : "seabios"
  scsi_hardware = "virtio-scsi-single"

  agent {
    enabled = var.qemu_agent
  }

  disk {
    datastore_id = var.datastore_id
    interface    = "scsi0"
    size         = var.disk_size_gb
    iothread     = true
    discard      = "on"
    ssd          = true
  }

  dynamic "network_device" {
    for_each = var.network_devices
    content {
      bridge  = network_device.value.bridge
      vlan_id = network_device.value.vlan_id
      model   = "virtio"
    }
  }

  dynamic "hostpci" {
    for_each = var.pcie_mapping != null ? [var.pcie_mapping] : []
    content {
      device  = "hostpci0"
      mapping = hostpci.value
      pcie    = true
      rombar  = true
      xvga    = false
    }
  }

  dynamic "initialization" {
    for_each = var.ip_address != null ? [1] : []
    content {
      datastore_id = var.datastore_id
      ip_config {
        ipv4 {
          address = var.ip_address
          gateway = var.gateway
        }
      }
      user_account {
        username = var.ssh_user
        keys     = var.ssh_public_keys
      }
    }
  }
}
