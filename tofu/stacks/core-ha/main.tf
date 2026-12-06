variable "pve_cluster_endpoint" {
  type        = string
  description = "Phase 1~2: https://10.10.10.14:8006 (pve-test), Phase 3: https://10.10.10.13:8006 (pve-main)"
}

variable "pve_api_token" {
  type      = string
  sensitive = true
}

variable "pve_insecure" {
  type    = bool
  default = true
}

variable "primary_node" {
  type        = string
  default     = "pve-test" # Phase 3(pve-main 은퇴 합류) 시 "pve-main"으로 전환
  description = "코어 프로덕션 HA VM의 주 가동 노드"
}

variable "secondary_node" {
  type        = string
  default     = "pve-test"
  description = "코어 프로덕션 HA VM의 페일오버 대기 및 비HA 보조 노드"
}

variable "ha_datastore" {
  type        = string
  default     = "local-lvm" # Phase 2(TrueNAS 도입) 시 "truenas-ssd-ha"로 전환
  description = "실시간 HA 대상 VM 디스크가 저장될 스토리지 ID"
}

variable "debian_lxc_template" {
  type    = string
  default = "local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst"
}

variable "ssh_public_keys" {
  type    = list(string)
  default = []
}

# ==============================================================================
# 1. 실시간 HA 프로덕션 VM (24GB 노트북 제약 내 상시 합계 <= 15GB 엄수)
#    (VMID 100 vm-infra-state는 bootstrap 단계에서 선행 생성되어 import 관리 권장)
# ==============================================================================

module "vm_core_prod" {
  source         = "../../modules/proxmox-vm"
  vm_id          = 110
  name           = "vm-core-prod"
  node_name      = var.primary_node
  description    = "HA Core Production (Caddy, Pocket ID, Vaultwarden, Immich, Paperless)"
  tags           = ["ha", "prod", "core"]
  startup_order  = 2
  cores          = 6
  memory_mb      = 10240
  datastore_id   = var.ha_datastore
  disk_size_gb   = 64
  network_devices = [
    { bridge = "vmbr0", vlan_id = 30 },
    { bridge = "vmbr0", vlan_id = 40 }
  ]
  ip_address      = "10.10.30.10/24"
  gateway         = "10.10.30.1"
  ssh_public_keys = var.ssh_public_keys
}

module "vm_haos" {
  source         = "../../modules/proxmox-vm"
  vm_id          = 120
  name           = "vm-haos"
  node_name      = var.primary_node
  description    = "HA Home Assistant OS Dedicated VM"
  tags           = ["ha", "prod", "smarthome"]
  startup_order  = 3
  cores          = 2
  memory_mb      = 3072
  datastore_id   = var.ha_datastore
  disk_size_gb   = 32
  network_devices = [
    { bridge = "vmbr0", vlan_id = 30 },
    { bridge = "vmbr0", vlan_id = 50 }
  ]
}

# ==============================================================================
# 2. 비HA 경량 LXC (24GB RAM 절약 & iGPU / NVENC 공유)
# ==============================================================================

module "lxc_media" {
  source           = "../../modules/proxmox-lxc"
  vm_id            = 210
  hostname         = "lxc-media"
  node_name        = var.primary_node
  description      = "Non-HA Media & Arr Stack (Jellyfin HW Transcoding)"
  tags             = ["non-ha", "media", "gpu-share"]
  cores            = 4
  memory_mb        = 3072
  datastore_id     = var.ha_datastore
  disk_size_gb     = 24
  template_file_id = var.debian_lxc_template
  vlan_id          = 30
  ip_address       = "10.10.30.30/24"
  gateway          = "10.10.30.1"
  ssh_public_keys  = var.ssh_public_keys
}

module "lxc_vision" {
  source           = "../../modules/proxmox-lxc"
  vm_id            = 220
  hostname         = "lxc-vision"
  node_name        = var.secondary_node
  description      = "Non-HA CCTV Vision NVR (Frigate + GTX 1660 Ti)"
  tags             = ["non-ha", "vision", "gpu-share"]
  cores            = 4
  memory_mb        = 2048
  datastore_id     = var.ha_datastore
  disk_size_gb     = 20
  template_file_id = var.debian_lxc_template
  vlan_id          = 30
  ip_address       = "10.10.30.31/24"
  gateway          = "10.10.30.1"
  ssh_public_keys  = var.ssh_public_keys
}

# ==============================================================================
# 3. 온디맨드 게임 서버 VM (pve-test 상주, HA 페일오버 유입 시 자동 일시 정지)
# ==============================================================================

module "vm_gameserver" {
  source          = "../../modules/proxmox-vm"
  vm_id           = 250
  name            = "vm-gameserver"
  node_name       = var.secondary_node
  description     = "On-Demand Game Server (Auto-yields RAM on HA failover)"
  tags            = ["non-ha", "gameserver", "auto-yield"]
  on_boot         = false
  startup_order   = 50
  cores           = 6
  memory_mb       = 12288
  datastore_id    = var.ha_datastore
  disk_size_gb    = 80
  network_devices = [{ bridge = "vmbr0", vlan_id = 40 }]
  ip_address      = "10.10.40.50/24"
  gateway         = "10.10.40.1"
  ssh_public_keys = var.ssh_public_keys
}
