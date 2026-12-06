terraform {
  required_version = ">= 1.7.0"

  # 100% 로컬 호스팅 Garage S3 백엔드 (vm-infra-state: 10.10.10.20:3900)
  # 실행 시 OpenBao에서 AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY 환경변수만 런타임 주입
  backend "s3" {
    bucket                      = "tofu-state"
    key                         = "core-ha/terraform.tfstate"
    region                      = "homelab-local"
    endpoints                   = { s3 = "http://10.10.10.20:3900" }
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
  }

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.111"
    }
  }
}

provider "proxmox" {
  endpoint  = var.pve_cluster_endpoint
  api_token = var.pve_api_token
  insecure  = var.pve_insecure
}
