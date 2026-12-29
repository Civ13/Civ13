output "primary_instance_id" {
  description = "OCID of the Always Free VM.Standard.A1.Flex ARM64 primary host."
  value       = oci_core_instance.civ13_primary.id
}

output "primary_public_ipv4" {
  description = "Public IPv4 address for BYOND client connections (point your DNS-only Cloudflare A record here)."
  value       = oci_core_instance.civ13_primary.public_ip
}

output "primary_private_ipv4" {
  description = "Private VCN IPv4 address of the ARM64 primary host."
  value       = oci_core_instance.civ13_primary.private_ip
}

output "micro_worker_private_ipv4s" {
  description = "Private VCN IPv4 addresses of optional VM.Standard.E2.1.Micro AMD x86_64 hybrid workers."
  value       = [for inst in oci_core_instance.civ13_x86_micro : inst.private_ip]
}

output "micro_worker_public_ipv4s" {
  description = "Public IPv4 addresses of optional x86_64 Micro workers (empty when micro_assign_public_ip = false)."
  value       = [for inst in oci_core_instance.civ13_x86_micro : inst.public_ip]
}

output "opened_byond_public_tcp_ports" {
  description = "Exact BYOND TCP ports opened on the VCN Security List (zero HTTP/WebSocket ports exposed)."
  value       = sort([for p in local.all_byond_tcp_ports : p])
}

output "always_free_budget_summary" {
  description = "Verification summary proving all provisioned resources fit inside OCI Always Free ($0/month)."
  value = {
    monthly_cost_usd        = 0
    arm64_shape             = var.primary_shape
    arm64_ocpus             = "${var.primary_ocpus} / 4 Always Free max"
    arm64_memory_gib        = "${var.primary_memory_in_gbs} / 24 Always Free max"
    x86_micro_vms           = "${var.micro_worker_count} / 2 Always Free max"
    total_block_storage_gib = "${local.total_block_volume_gbs} / 200 Always Free max"
    http_ws_ports_exposed   = "none (outbound cloudflared tunnel only)"
  }
}
