# Production environment variables

# Proxmox config
variable "api_url" {
  description = "The URL of the Proxmox API"
}

variable "cf_client_id" {
  description = "Cloudflare Access Client ID"
  sensitive   = true
}

variable "cf_client_secret" {
  description = "Cloudflare Access Client Secret"
  sensitive   = true
}

variable "api_token_id" {
  description = "Proxmox API Token ID"
  sensitive   = true
}

variable "api_token_secret" {
  description = "Proxmox API Token Secret"
  sensitive   = true
}

# VM config
variable "proxmox_node" {
  description = "Proxmox node to deploy VMs on"
  default     = "pve"
}

variable "template_vm_base" {
  description = "Base VM template name to clone from"
}

variable "storage_pool" {
  description = "Storage pool to use for VM disks"
  default     = "local-zfs"
}

variable "network_bridge" {
  description = "Network bridge to connect VMs to"
  default     = "vmbr0"
}

variable "ssh_public_key_path" {
  description = "Path to SSH public key file"
}

# Network config
variable "master_ip" {
  description = "IP address for the master node"
}

variable "worker_ips" {
  description = "List of IP addresses for worker nodes"
  type        = list(string)
}

variable "network_prefix" {
  description = "Network prefix (CIDR notation)"
}

variable "gateway" {
  description = "Network gateway address"
}

variable "hermes_agent_ip" {
  description = "IP address for the Hermes Agent standalone VM"
  type        = string
}

variable "data_store_ip" {
  description = "IP address for the data-store (Garage S3) standalone VM"
  type        = string
}

variable "research_ops_cp_ip" {
  description = "IP address for the research-ops Control Plane VM"
  type        = string
}

variable "research_ops_cp_restore_test_enabled" {
  description = "Create the disposable research-ops-cp restore rehearsal VM"
  type        = bool
  default     = false
}

variable "research_ops_cp_restore_test_ip" {
  description = "IP address for the research-ops-cp restore rehearsal VM (required only when it is enabled)"
  type        = string
  default     = null

  validation {
    condition     = var.research_ops_cp_restore_test_ip == null || var.research_ops_cp_restore_test_ip != var.research_ops_cp_ip
    error_message = "research_ops_cp_restore_test_ip must differ from research_ops_cp_ip."
  }
}

variable "meas_enabled" {
  description = "Create the temporary network measurement VM. Disabled by default."
  type        = bool
  default     = false
}

variable "meas_vm_ip" {
  description = "IPv4 address for the temporary network measurement VM (set TF_VAR_meas_vm_ip only when meas_enabled is true)"
  type        = string
  default     = null

  validation {
    condition     = !var.meas_enabled || (var.meas_vm_ip != null && can(cidrhost("${var.meas_vm_ip}/32", 0)))
    error_message = "meas_vm_ip must be set to an IPv4 address when meas_enabled is true."
  }
}
