terraform {
  required_version = ">= 1.7.0"

  backend "s3" {
    bucket                      = "tofu-state"
    key                         = "ai-node/terraform.tfstate"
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
  endpoint  = var.pve_ai_endpoint
  api_token = var.pve_ai_api_token
  insecure  = var.pve_insecure
}
