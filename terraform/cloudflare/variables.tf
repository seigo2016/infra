# Cloudflare root variables. Account ID, zone ID and the API token are
# TF_VAR_* in .env and never committed.

variable "cloudflare_api_token" {
  description = "Cloudflare API token (see docs/standards/research-ops-cp-restore.md for the required permissions)"
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID that owns the Tunnel, Access objects and R2 bucket"
  type        = string
  sensitive   = true
}

variable "cloudflare_zone_id" {
  description = "Zone ID of the zone that holds research_ops_hostname"
  type        = string
  sensitive   = true
}

variable "cloudflare_team_name" {
  description = "Zero Trust team name (the <team> in <team>.cloudflareaccess.com). Set via TF_VAR_cloudflare_team_name."
  type        = string
}

variable "research_ops_hostname" {
  description = "Public hostname of the research-ops Control Plane"
  type        = string
}

variable "research_ops_metrics_hostname" {
  description = "Hostname the external monitor reads the VM's metrics from"
  type        = string
}

variable "research_ops_origin_service" {
  description = "Origin the Tunnel forwards to, on the Control Plane VM's loopback"
  type        = string
}

variable "research_ops_tunnel_name" {
  description = "Name of the Cloudflare Tunnel for the Control Plane"
  type        = string
}

variable "research_ops_access_clients" {
  description = "One Access service token per client (e.g. one per Bridge host). Removing a name and applying revokes that client at the edge."
  type        = set(string)
}

variable "research_ops_service_token_duration" {
  description = "Validity of each Access service token"
  type        = string
  default     = "8760h"
}

variable "research_ops_backup_bucket" {
  description = "R2 bucket for pgBackRest and pg_dump backups of the Control Plane"
  type        = string
}

variable "research_ops_backup_bucket_location" {
  description = "R2 location hint for the backup bucket (honoured only on first creation)"
  type        = string
  default     = "apac"
}

variable "research_ops_people_policy_id" {
  description = "ID of an existing reusable Access policy that lets people in with a browser (managed outside this module). Empty: service tokens only."
  type        = string
  default     = ""
}

variable "meas_enabled" {
  description = "Create the temporary network measurement Tunnel, DNS and Access resources. Disabled by default."
  type        = bool
  default     = false
}

variable "meas_tunnel_name" {
  description = "Name of the dedicated Cloudflare Tunnel for the temporary network measurement VM"
  type        = string
  default     = "meas-vm"
}

variable "meas_hostnames" {
  description = "Map of temporary measurement route names to public hostnames"
  type        = map(string)
  default = {
    lab-a = "lab-a.seigo2016.com"
    lab-b = "lab-b.seigo2016.com"
    lab-c = "lab-c.seigo2016.com"
    lab-d = "lab-d.seigo2016.com"
  }
}

variable "meas_origin_services" {
  description = "Map of measurement route names (same keys as meas_hostnames) to loopback origins on the temporary VM, e.g. http://127.0.0.1:<port>. Required only when meas_enabled is true."
  type        = map(string)
  default     = {}
}

variable "meas_allowed_ips" {
  description = "Source CIDRs permitted to reach the temporary network measurement hostnames. Required (non-empty) only when meas_enabled is true; never commit its value."
  type        = list(string)
  sensitive   = true
  default     = []

  validation {
    condition     = alltrue([for cidr in var.meas_allowed_ips : can(cidrnetmask(cidr))])
    error_message = "meas_allowed_ips must contain IPv4 or IPv6 CIDR ranges."
  }
}

variable "sensorpi_enabled" {
  description = "Create the Tunnel, DNS record and Access application for SSH to the sensorpi Raspberry Pi"
  type        = bool
  default     = false
}

variable "sensorpi_tunnel_name" {
  description = "Name of the dedicated Cloudflare Tunnel for the sensorpi Raspberry Pi"
  type        = string
  default     = "sensorpi"
}

variable "sensorpi_ssh_hostname" {
  description = "Public hostname for SSH to the sensorpi Raspberry Pi. Keep it one label under the zone (Universal SSL does not cover deeper names)."
  type        = string
  default     = "ssh-sensorpi.seigo2016.com"
}

variable "sensorpi_people_policy_id" {
  description = "ID of an existing reusable Access policy that admits only the owner with a browser login (managed outside this module). Required when sensorpi_enabled is true."
  type        = string
  default     = ""
}
