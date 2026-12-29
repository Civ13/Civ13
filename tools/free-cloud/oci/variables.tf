# Oracle Cloud Always Free variables with strict $0/month hard guards.
# Every shape, CPU, memory, block storage, and public port input is validated
# so `terraform plan` / `terraform apply` refuses paid resources or public HTTP/WS ports.

variable "tenancy_ocid" {
  description = "OCI Tenancy OCID."
  type        = string
}

variable "user_ocid" {
  description = "OCI User OCID."
  type        = string
}

variable "fingerprint" {
  description = "API signing key fingerprint."
  type        = string
}

variable "private_key_path" {
  description = "Local filesystem path to the OCI API private key PEM file."
  type        = string
}

variable "region" {
  description = "OCI home region identifier (Always Free Ampere A1 and Micro instances must run in the tenancy home region)."
  type        = string
}

variable "compartment_ocid" {
  description = "Compartment OCID where the Civ13 Always Free stack will be created (use tenancy_ocid for root compartment)."
  type        = string
}

variable "availability_domain_index" {
  description = "0-based availability domain index in the home region (0, 1, or 2; try another index if A1 capacity is temporarily full in AD 0)."
  type        = number
  default     = 0

  validation {
    condition     = var.availability_domain_index >= 0 && var.availability_domain_index <= 2 && floor(var.availability_domain_index) == var.availability_domain_index
    error_message = "availability_domain_index must be 0, 1, or 2."
  }
}

variable "name_prefix" {
  description = "Resource name prefix."
  type        = string
  default     = "civ13-free"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,23}$", var.name_prefix))
    error_message = "name_prefix must be 2-24 lowercase letters, digits, and hyphens starting with a letter."
  }
}

variable "ssh_public_key" {
  description = "SSH Ed25519 or RSA public key installed for the ubuntu admin user."
  type        = string

  validation {
    condition     = can(regex("^(ssh-(ed25519|rsa)|ecdsa-sha2-nistp(256|384|521))\\s+[A-Za-z0-9+/=]+", trimspace(var.ssh_public_key)))
    error_message = "ssh_public_key must be a valid OpenSSH public key line."
  }
}

# -- Always Free Compute & Storage Hard Guards --------------------------------

variable "primary_shape" {
  description = "Primary host shape. Locked strictly to Always Free Ampere ARM64 VM.Standard.A1.Flex."
  type        = string
  default     = "VM.Standard.A1.Flex"

  validation {
    condition     = var.primary_shape == "VM.Standard.A1.Flex"
    error_message = "Always Free guard: primary_shape must be VM.Standard.A1.Flex (paid shapes are refused)."
  }
}

variable "primary_ocpus" {
  description = "Ampere A1 OCPUs for the primary host (Always Free maximum: 4 OCPUs)."
  type        = number
  default     = 4

  validation {
    condition     = var.primary_ocpus >= 1 && var.primary_ocpus <= 4 && floor(var.primary_ocpus) == var.primary_ocpus
    error_message = "Always Free guard: primary_ocpus must be an integer between 1 and 4."
  }
}

variable "primary_memory_in_gbs" {
  description = "RAM in GiB for the primary Ampere A1 host (Always Free maximum: 24 GiB)."
  type        = number
  default     = 24

  validation {
    condition     = var.primary_memory_in_gbs >= 4 && var.primary_memory_in_gbs <= 24 && floor(var.primary_memory_in_gbs) == var.primary_memory_in_gbs
    error_message = "Always Free guard: primary_memory_in_gbs must be an integer between 4 and 24."
  }
}

variable "primary_boot_volume_gbs" {
  description = "Boot volume size in GiB for the primary Ampere A1 host (50..200 GiB; total across all VMs must not exceed 200 GiB)."
  type        = number
  default     = 200

  validation {
    condition     = var.primary_boot_volume_gbs >= 50 && var.primary_boot_volume_gbs <= 200 && floor(var.primary_boot_volume_gbs) == var.primary_boot_volume_gbs
    error_message = "Always Free guard: primary_boot_volume_gbs must be an integer from 50 to 200 GiB."
  }
}

variable "primary_boot_volume_vpus_per_gb" {
  description = "Block volume performance tier (10 = Balanced / Lower Cost, covered by Always Free; higher paid ultra-high tiers refused)."
  type        = number
  default     = 10

  validation {
    condition     = contains([10, 20], var.primary_boot_volume_vpus_per_gb)
    error_message = "Always Free guard: primary_boot_volume_vpus_per_gb must be 10 (Balanced) or 20 (Higher Performance within Always Free VPU budget); paid ultra tiers are refused."
  }
}

variable "micro_worker_count" {
  description = "Optional count of Always Free AMD x86_64 Micro VMs (0, 1, or 2) paired with the ARM64 primary host. Reduce primary_boot_volume_gbs so total boot storage stays <= 200 GiB (for example 100 + 2*50 = 200)."
  type        = number
  default     = 0

  validation {
    condition     = contains([0, 1, 2], var.micro_worker_count)
    error_message = "Always Free guard: micro_worker_count must be 0, 1, or 2 (OCI Always Free allows at most 2 VM.Standard.E2.1.Micro instances)."
  }
}

variable "micro_shape" {
  description = "Optional hybrid x86_64 worker shape. Locked strictly to Always Free VM.Standard.E2.1.Micro."
  type        = string
  default     = "VM.Standard.E2.1.Micro"

  validation {
    condition     = var.micro_shape == "VM.Standard.E2.1.Micro"
    error_message = "Always Free guard: micro_shape must be VM.Standard.E2.1.Micro (paid shapes are refused)."
  }
}

variable "micro_boot_volume_gbs" {
  description = "Boot volume size in GiB per x86_64 Micro worker when micro_worker_count > 0 (minimum 50 GiB on OCI Ubuntu images)."
  type        = number
  default     = 50

  validation {
    condition     = var.micro_boot_volume_gbs >= 50 && var.micro_boot_volume_gbs <= 150 && floor(var.micro_boot_volume_gbs) == var.micro_boot_volume_gbs
    error_message = "Always Free guard: micro_boot_volume_gbs must be an integer between 50 and 150 GiB."
  }
}

variable "micro_assign_public_ip" {
  description = "Whether optional x86_64 Micro workers get free ephemeral public IPv4s so cloud-init can reach Ubuntu/GitHub/BYOND repositories over the Internet Gateway without a paid NAT Gateway (VCN Security List and host iptables still restrict inbound traffic)."
  type        = bool
  default     = true
}

# -- Network & Port Security Hard Guards --------------------------------------

variable "vcn_cidr" {
  description = "Private CIDR block for the Civ13 VCN."
  type        = string
  default     = "10.13.0.0/16"
}

variable "subnet_cidr" {
  description = "Subnet CIDR block inside the Civ13 VCN."
  type        = string
  default     = "10.13.1.0/24"
}

variable "byond_public_tcp_ports" {
  description = "Minimal public BYOND TCP ports opened on the VCN Security List: 1713 (doorman), 1714 (front-door gateway), 1730 (routing relay). HTTP/WebSocket/internal ports are strictly refused and routed only over cloudflared."
  type        = list(number)
  default     = [1713, 1714, 1730]

  validation {
    condition = (
      length(var.byond_public_tcp_ports) >= 1 &&
      length(var.byond_public_tcp_ports) <= 16 &&
      alltrue([for p in var.byond_public_tcp_ports : p >= 1024 && p <= 65535 && floor(p) == p]) &&
      alltrue([for p in var.byond_public_tcp_ports : !contains([80, 443, 1731, 2021, 8080, 8443, 8787, 47302, 47310, 47400, 47401, 55581], p)])
    )
    error_message = "Security guard: byond_public_tcp_ports must only contain unprivileged BYOND game/relay/doorman TCP ports (1024..65535) and NEVER HTTP/WebSocket/loopback ports (80, 443, 1731 relay control, 2021 Hotel Delphine, 8787 unloaded_store, 47302 discord_activity, 47310 BSM operator API, 55581 chat_translator)."
  }
}

variable "extra_byond_tcp_ports" {
  description = "Optional direct BYOND companion game TCP ports (for example [1901, 1921, 1925, 1941, 1961, 1981, 2001, 2002, 2003, 2041] when companion servers are listed directly on the BYOND hub). Hotel Delphine (2021) and all HTTP/WebSocket/loopback ports remain strictly refused."
  type        = list(number)
  default     = [1901, 1921, 1925, 1941, 1961, 1981, 2001, 2002, 2003, 2041]

  validation {
    condition = (
      length(var.extra_byond_tcp_ports) <= 24 &&
      alltrue([for p in var.extra_byond_tcp_ports : p >= 1024 && p <= 65535 && floor(p) == p]) &&
      alltrue([for p in var.extra_byond_tcp_ports : !contains([80, 443, 1731, 2021, 8080, 8443, 8787, 47302, 47310, 47400, 47401, 55581], p)])
    )
    error_message = "Security guard: extra_byond_tcp_ports cannot expose HTTP/WebSocket/internal ports (80, 443, 1731, 2021 Hotel Delphine, 8787, 47302, 47310, 55581)."
  }
}

variable "ssh_ingress_cidr" {
  description = "Optional operator IPv4 CIDR (for example 203.0.113.10/32) allowed to reach port 22/tcp directly. Leave empty (default) when using Cloudflare Zero Trust SSH, Tailscale, or OCI Bastion."
  type        = string
  default     = ""

  validation {
    condition     = var.ssh_ingress_cidr == "" || can(cidrhost(var.ssh_ingress_cidr, 0))
    error_message = "ssh_ingress_cidr must be empty or a valid IPv4 CIDR block."
  }
}

variable "allow_world_ssh" {
  description = "Explicit override required if ssh_ingress_cidr is set to 0.0.0.0/0 (not recommended)."
  type        = bool
  default     = false
}

# -- Cloud-Init & Bootstrap Settings ------------------------------------------

variable "public_byond_hostname" {
  description = "DNS hostname (A record pointing to the OCI public IPv4 with Cloudflare orange-cloud proxy OFF / DNS-only) or literal IPv4 that players use for byond:// joins."
  type        = string
  default     = ""
}

variable "asset_cdn_base_url" {
  description = "Base URL of the Cloudflare Worker + R2 asset CDN (for example https://assets.example.com). Game prefixes (/civ13, /ps13, /kepler) are appended per group."
  type        = string
  default     = ""
}

variable "status_push_url" {
  description = "Optional Cloudflare Worker status push endpoint (for example https://assets.example.com/status.json) for Manager.Cli."
  type        = string
  default     = ""
}

variable "x86_runtime" {
  description = "32-bit x86 user-mode runtime on ARM64 Ubuntu 24.04 (auto, fex, box86, or qemu)."
  type        = string
  default     = "auto"

  validation {
    condition     = contains(["auto", "fex", "box86", "qemu"], var.x86_runtime)
    error_message = "x86_runtime must be one of: auto, fex, box86, qemu."
  }
}

variable "enable_all_companion_games" {
  description = "Enable all 9 companion games beside main-world in earth.json (all 10 BSM games active, sleeping on idle / cold disk to fit inside 24 GiB RAM)."
  type        = bool
  default     = true
}

variable "civ13_repo_url" {
  description = "Git URL for the Civ13 repository cloned during cloud-init bootstrap."
  type        = string
  default     = "https://github.com/Civ13/Civ13.git"
}

variable "civ13_repo_branch" {
  description = "Git branch tracked by unattended auto-updates on the OCI host."
  type        = string
  default     = "master"
}
