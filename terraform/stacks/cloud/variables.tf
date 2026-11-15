variable "oci_tenancy_ocid" {
  description = "OCI Tenancy OCID"
  type        = string
}

variable "oci_user_ocid" {
  description = "OCI User OCID"
  type        = string
}

variable "oci_fingerprint" {
  description = "OCI API Key Fingerprint"
  type        = string
}

variable "oci_private_key" {
  description = "OCI API Private Key"
  type        = string
  sensitive   = true
}

variable "oci_region" {
  description = "OCI Home/Primary Region"
  type        = string
  default     = "ap-seoul-1"
}

variable "b2_application_key_id" {
  description = "Backblaze B2 Application Key ID"
  type        = string
}

variable "b2_application_key" {
  description = "Backblaze B2 Application Key"
  type        = string
  sensitive   = true
}
