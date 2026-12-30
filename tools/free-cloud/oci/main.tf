# Oracle Cloud Always Free ($0/month) infrastructure for Civ13 + BSM + civ13-core.
#
# Guardrails enforced at plan & apply time:
# 1. Compute shapes locked strictly to VM.Standard.A1.Flex (<= 4 OCPUs, <= 24 GiB RAM)
#    and optional 0..2x VM.Standard.E2.1.Micro (AMD x86_64, 1 GiB RAM each).
# 2. Total Block Volume storage across primary + optional Micro workers <= 200 GiB.
# 3. Free Internet Gateway only (zero paid NAT Gateway, Load Balancer, or WAF).
# 4. Security List opens ONLY configured BYOND TCP ports; all HTTP/WebSocket traffic
#    (Discord Activity, Hotel Delphine, Replay Viewer, Browser Voice, BSM Operator API)
#    rides outbound-only over cloudflared and never touches public OCI ports.

locals {
  total_block_volume_gbs = var.primary_boot_volume_gbs + (var.micro_worker_count * var.micro_boot_volume_gbs)
  all_byond_tcp_ports    = distinct(concat(var.byond_public_tcp_ports, var.extra_byond_tcp_ports))
  forbidden_public_ports = [80, 443, 1731, 2021, 8080, 8443, 8787, 47302, 47310, 47400, 47401, 55581]
  forbidden_overlap      = setintersection(toset(local.all_byond_tcp_ports), toset(local.forbidden_public_ports))
  ssh_enabled            = trimspace(var.ssh_ingress_cidr) != ""
  ad_name                = data.oci_identity_availability_domains.ads.availability_domains[var.availability_domain_index].name
}

check "always_free_200gb_block_storage_cap" {
  assert {
    condition     = local.total_block_volume_gbs <= 200
    error_message = "Always Free guard failed: total block storage (${local.total_block_volume_gbs} GiB) exceeds OCI Always Free 200 GiB cap. Lower primary_boot_volume_gbs (for example 100 GiB when micro_worker_count = 2)."
  }
}

check "ssh_world_open_guard" {
  assert {
    condition     = !local.ssh_enabled || var.ssh_ingress_cidr != "0.0.0.0/0" || var.allow_world_ssh
    error_message = "Security guard failed: ssh_ingress_cidr is 0.0.0.0/0 without allow_world_ssh = true. Use an operator /32 CIDR or leave ssh_ingress_cidr empty and connect via Cloudflare Access / Tailscale."
  }
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.tenancy_ocid
}

data "oci_core_images" "ubuntu_2404_arm64" {
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = var.primary_shape
  state                    = "AVAILABLE"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

data "oci_core_images" "ubuntu_2404_x86_micro" {
  count                    = var.micro_worker_count > 0 ? 1 : 0
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = var.micro_shape
  state                    = "AVAILABLE"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

# -- Networking (Free VCN + Free Internet Gateway + Minimal Security List) ----

resource "oci_core_vcn" "civ13" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = [var.vcn_cidr]
  display_name   = "${var.name_prefix}-vcn"
  dns_label      = "civ13vcn"
}

resource "oci_core_internet_gateway" "civ13" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.civ13.id
  display_name   = "${var.name_prefix}-igw"
  enabled        = true
}

resource "oci_core_route_table" "civ13_public" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.civ13.id
  display_name   = "${var.name_prefix}-public-rt"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.civ13.id
  }
}

resource "oci_core_security_list" "civ13_byond_only" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.civ13.id
  display_name   = "${var.name_prefix}-byond-only-sl"

  # Outbound: allow HTTPS/QUIC (cloudflared tunnel, Cloudflare R2 uploads, GitHub git fetch, BYOND hub).
  egress_security_rules {
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    protocol         = "all"
    stateless        = false
  }

  # Inbound BYOND TCP ports ONLY (doorman, front-door gate, routing relay, optional companion ports).
  dynamic "ingress_security_rules" {
    for_each = toset([for p in local.all_byond_tcp_ports : tostring(p)])
    content {
      protocol    = "6" # TCP
      source      = "0.0.0.0/0"
      source_type = "CIDR_BLOCK"
      stateless   = false
      description = "BYOND public TCP port ${ingress_security_rules.value}"

      tcp_options {
        min = tonumber(ingress_security_rules.value)
        max = tonumber(ingress_security_rules.value)
      }
    }
  }

  # Optional restricted operator SSH ingress (disabled by default when ssh_ingress_cidr == "").
  dynamic "ingress_security_rules" {
    for_each = local.ssh_enabled ? [var.ssh_ingress_cidr] : []
    content {
      protocol    = "6" # TCP
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
      description = "Restricted operator SSH ingress"

      tcp_options {
        min = 22
        max = 22
      }
    }
  }

  # Internal VCN subnet communication when pairing the ARM64 primary with optional x86_64 Micro workers.
  dynamic "ingress_security_rules" {
    for_each = var.micro_worker_count > 0 ? [var.subnet_cidr] : []
    content {
      protocol    = "all"
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
      description = "Private VCN traffic between ARM64 primary and hybrid x86_64 Micro workers"
    }
  }

  # ICMP Path MTU Discovery (Type 3, Code 4 - required so TCP MSS clamping does not stall large BYOND .rsc packets).
  ingress_security_rules {
    protocol    = "1" # ICMP
    source      = "0.0.0.0/0"
    source_type = "CIDR_BLOCK"
    stateless   = false
    description = "ICMP fragmentation needed (Path MTU discovery)"

    icmp_options {
      type = 3
      code = 4
    }
  }
}

resource "oci_core_subnet" "civ13_public" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.civ13.id
  cidr_block                 = var.subnet_cidr
  display_name               = "${var.name_prefix}-subnet"
  dns_label                  = "civ13sub"
  prohibit_public_ip_on_vnic = false
  route_table_id             = oci_core_route_table.civ13_public.id
  security_list_ids          = [oci_core_security_list.civ13_byond_only.id]
}

# -- Primary Always Free ARM64 Host (VM.Standard.A1.Flex, 4 OCPU, 24 GiB RAM) -

resource "oci_core_instance" "civ13_primary" {
  availability_domain                 = local.ad_name
  compartment_id                      = var.compartment_ocid
  display_name                        = "${var.name_prefix}-arm64-primary"
  shape                               = var.primary_shape
  is_pv_encryption_in_transit_enabled = true

  shape_config {
    ocpus         = var.primary_ocpus
    memory_in_gbs = var.primary_memory_in_gbs
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.civ13_public.id
    display_name     = "${var.name_prefix}-primary-vnic"
    hostname_label   = "civ13primary"
    assign_public_ip = true
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu_2404_arm64.images[0].id
    boot_volume_size_in_gbs = var.primary_boot_volume_gbs
    boot_volume_vpus_per_gb = var.primary_boot_volume_vpus_per_gb
  }

  metadata = {
    ssh_authorized_keys = trimspace(var.ssh_public_key)
    user_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
      host_role                  = "primary"
      host_id                    = "oci-arm-primary"
      byond_tcp_ports            = join(" ", [for p in local.all_byond_tcp_ports : tostring(p)])
      public_byond_hostname      = var.public_byond_hostname
      asset_cdn_base_url         = var.asset_cdn_base_url
      status_push_url            = var.status_push_url
      x86_runtime                = var.x86_runtime
      enable_all_companion_games = var.enable_all_companion_games ? "1" : "0"
      civ13_repo_url             = var.civ13_repo_url
      civ13_repo_branch          = var.civ13_repo_branch
    }))
  }

  lifecycle {
    precondition {
      condition     = var.primary_shape == "VM.Standard.A1.Flex" && var.primary_ocpus <= 4 && var.primary_memory_in_gbs <= 24
      error_message = "Always Free hard guard: primary instance must be VM.Standard.A1.Flex with <= 4 OCPUs and <= 24 GiB RAM."
    }

    precondition {
      condition     = local.total_block_volume_gbs <= 200
      error_message = "Always Free hard guard: total boot/block volume storage (${local.total_block_volume_gbs} GiB) exceeds 200 GiB Always Free limit."
    }

    precondition {
      condition     = length(local.forbidden_overlap) == 0
      error_message = "Security hard guard: HTTP/WebSocket/internal ports must never be exposed on public OCI ingress; use cloudflared tunnel."
    }

    precondition {
      condition     = !local.ssh_enabled || var.ssh_ingress_cidr != "0.0.0.0/0" || var.allow_world_ssh
      error_message = "Security hard guard: refusing 0.0.0.0/0 SSH ingress unless allow_world_ssh = true."
    }
  }
}

# -- Optional Hybrid Always Free AMD x86_64 Micro Workers (0..2 VMs) ----------

resource "oci_core_instance" "civ13_x86_micro" {
  count                               = var.micro_worker_count
  availability_domain                 = local.ad_name
  compartment_id                      = var.compartment_ocid
  display_name                        = "${var.name_prefix}-x86-micro-${count.index + 1}"
  shape                               = var.micro_shape
  is_pv_encryption_in_transit_enabled = true

  create_vnic_details {
    subnet_id        = oci_core_subnet.civ13_public.id
    display_name     = "${var.name_prefix}-micro-${count.index + 1}-vnic"
    hostname_label   = "civ13micro${count.index + 1}"
    assign_public_ip = var.micro_assign_public_ip
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu_2404_x86_micro[0].images[0].id
    boot_volume_size_in_gbs = var.micro_boot_volume_gbs
    boot_volume_vpus_per_gb = 10
  }

  metadata = {
    ssh_authorized_keys = trimspace(var.ssh_public_key)
    user_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
      host_role                  = "x86-micro-worker"
      host_id                    = "oci-x86-micro-${count.index + 1}"
      byond_tcp_ports            = "1713 1714"
      public_byond_hostname      = var.public_byond_hostname
      asset_cdn_base_url         = var.asset_cdn_base_url
      status_push_url            = ""
      x86_runtime                = "native"
      enable_all_companion_games = "0"
      civ13_repo_url             = var.civ13_repo_url
      civ13_repo_branch          = var.civ13_repo_branch
    }))
  }

  lifecycle {
    precondition {
      condition     = var.micro_shape == "VM.Standard.E2.1.Micro" && var.micro_worker_count <= 2
      error_message = "Always Free hard guard: micro workers must use VM.Standard.E2.1.Micro with count <= 2."
    }

    precondition {
      condition     = local.total_block_volume_gbs <= 200
      error_message = "Always Free hard guard: total boot/block volume storage (${local.total_block_volume_gbs} GiB) exceeds 200 GiB Always Free limit."
    }
  }
}
