terraform {
  required_version = ">= 1.7.0"

  # 클라우드 리소스 State 역시 외부 클라우드 대신 홈랩 내부 Garage S3에 100% 로컬 보관
  backend "s3" {
    bucket                      = "tofu-state"
    key                         = "cloud-oci/terraform.tfstate"
    region                      = "homelab-local"
    endpoints                   = { s3 = "http://10.10.10.20:3900" }
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
  }

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 8.20"
    }
  }
}

provider "oci" {
  tenancy_ocid = var.oci_tenancy_ocid
  user_ocid    = var.oci_user_ocid
  fingerprint  = var.oci_fingerprint
  private_key  = var.oci_private_key
  region       = var.oci_region
}
