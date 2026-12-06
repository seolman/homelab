variable "oci_tenancy_ocid" {
  type      = string
  sensitive = true
}

variable "oci_user_ocid" {
  type      = string
  sensitive = true
}

variable "oci_fingerprint" {
  type      = string
  sensitive = true
}

variable "oci_private_key" {
  type      = string
  sensitive = true
}

variable "oci_region" {
  type    = string
  default = "ap-chuncheon-1"
}

variable "compartment_ocid" {
  type = string
}

variable "availability_domain" {
  type = string
}

variable "ubuntu_arm64_image_ocid" {
  type = string
}

variable "ssh_public_key" {
  type = string
}

resource "oci_core_vcn" "dokploy_vcn" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = ["10.90.0.0/16"]
  display_name   = "homelab-dokploy-vcn"
  dns_label      = "dokployvcn"
}

resource "oci_core_internet_gateway" "igw" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dokploy_vcn.id
  display_name   = "homelab-dokploy-igw"
}

resource "oci_core_route_table" "public_rt" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dokploy_vcn.id
  display_name   = "homelab-dokploy-rt"

  route_rules {
    network_entity_id = oci_core_internet_gateway.igw.id
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
  }
}

# 보안 정책: 외부에는 오직 HTTP(80)/HTTPS(443)와 WireGuard/Tailscale UDP만 개방
# Dokploy 관리 대시보드(3000) 및 SSH(22)는 공인 인터넷에 개방하지 않고 VPN 터널 내부로만 접속!
resource "oci_core_security_list" "dokploy_sl" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dokploy_vcn.id
  display_name   = "homelab-dokploy-sl"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  # HTTP / HTTPS (외부 공개 경량 웹서비스용)
  ingress_security_rules {
    protocol = "6" # TCP
    source   = "0.0.0.0/0"
    tcp_options {
      min = 80
      max = 80
    }
  }

  ingress_security_rules {
    protocol = "6" # TCP
    source   = "0.0.0.0/0"
    tcp_options {
      min = 443
      max = 443
    }
  }

  # Tailscale / WireGuard 직접 연결용 UDP (관리 채널)
  ingress_security_rules {
    protocol = "17" # UDP
    source   = "0.0.0.0/0"
    udp_options {
      min = 41641
      max = 41641
    }
  }
}

resource "oci_core_subnet" "public_subnet" {
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.dokploy_vcn.id
  cidr_block        = "10.90.1.0/24"
  display_name      = "homelab-dokploy-subnet"
  route_table_id    = oci_core_route_table.public_rt.id
  security_list_ids = [oci_core_security_list.dokploy_sl.id]
}

resource "oci_core_instance" "oci_ampere" {
  compartment_id      = var.compartment_ocid
  availability_domain = var.availability_domain
  display_name        = "oci-ampere-dokploy"
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = 4
    memory_in_gbs = 24
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.public_subnet.id
    assign_public_ip = true
  }

  source_details {
    source_type             = "image"
    source_id               = var.ubuntu_arm64_image_ocid
    boot_volume_size_in_gbs = 150
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
  }
}

output "oci_public_ip" {
  value = oci_core_instance.oci_ampere.public_ip
}
