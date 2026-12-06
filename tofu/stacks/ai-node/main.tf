variable "pve_ai_endpoint" {
  type    = string
  default = "https://10.10.10.12:8006"
}

variable "pve_ai_api_token" {
  type      = string
  sensitive = true
}

variable "pve_insecure" {
  type    = bool
  default = true
}

variable "datastore_id" {
  type    = string
  default = "local-lvm"
}

variable "r9700_pcie_mapping_name" {
  type        = string
  default     = "r9700-gpu"
  description = "Proxmox Datacenter -> Resource Mappings에 등록한 AI PRO R9700 PCIe 매핑 ID"
}

variable "ssh_public_keys" {
  type    = list(string)
  default = []
}

# VM 1: 추론 전용 VM (AI PRO R9700 32GB VRAM 패스스루)
module "vm_ai_inference" {
  source          = "../../modules/proxmox-vm"
  vm_id           = 300
  name            = "vm-ai-inference"
  node_name       = "pve-ai"
  description     = "Dedicated Inference Server (Radeon AI PRO R9700 32GB Passthrough)"
  tags            = ["ai", "inference", "gpu-passthrough"]
  startup_order   = 1
  cores           = 10
  memory_mb       = 24576
  datastore_id    = var.datastore_id
  disk_size_gb    = 120
  pcie_mapping    = var.r9700_pcie_mapping_name
  network_devices = [{ bridge = "vmbr0", vlan_id = 30 }]
  ip_address      = "10.10.30.100/24"
  gateway         = "10.10.30.1"
  ssh_public_keys = var.ssh_public_keys
}

# VM 2: 자율 에이전트 & GitOps Runner 전용 VM (추론 VM과 분리하여 재시작 간섭 방지)
module "vm_ai_agent" {
  source        = "../../modules/proxmox-vm"
  vm_id         = 310
  name          = "vm-ai-agent"
  node_name     = "pve-ai"
  description   = "Autonomous Ops Agent, Read-Only MCP Gateway & GitHub Self-Hosted Runner"
  tags          = ["ai", "agent", "gitops-runner"]
  startup_order = 2
  cores         = 8
  memory_mb     = 32768 # 현재 32GB 호스트 시절에는 8192~12288로 낮춰 시작 후 64GB 증설 시 확장
  datastore_id  = var.datastore_id
  disk_size_gb  = 100
  network_devices = [
    { bridge = "vmbr0", vlan_id = 30 },
    { bridge = "vmbr0", vlan_id = 10 }
  ]
  ip_address      = "10.10.30.101/24"
  gateway         = "10.10.30.1"
  ssh_public_keys = var.ssh_public_keys
}
