# Sensitive outputs are copied into ansible-vault (tunnel token) or into the
# client's local secret file (service tokens). They live only in the local,
# git-ignored state; read them with `terraform output -raw <name>`.

output "tunnel_id" {
  description = "ID of the research-ops Cloudflare Tunnel"
  value       = cloudflare_zero_trust_tunnel_cloudflared.research_ops.id
}

output "tunnel_token" {
  description = "Connector token for cloudflared on research-ops-cp (vault_research_ops_cloudflared_tunnel_token)"
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.research_ops.token
  sensitive   = true
}

output "access_client_ids" {
  description = "CF-Access-Client-Id per client"
  value       = { for name, token in cloudflare_zero_trust_access_service_token.research_ops : name => token.client_id }
}

output "access_client_secrets" {
  description = "CF-Access-Client-Secret per client"
  value       = { for name, token in cloudflare_zero_trust_access_service_token.research_ops : name => token.client_secret }
  sensitive   = true
}

output "access_client_expires_at" {
  description = "Expiry of each Access service token"
  value       = { for name, token in cloudflare_zero_trust_access_service_token.research_ops : name => token.expires_at }
}

output "api_access" {
  description = "Settings the API needs to check Access tokens (vault_research_ops_access)"
  value = {
    team_domain = "https://${var.cloudflare_team_name}.cloudflareaccess.com"
    aud         = cloudflare_zero_trust_access_application.research_ops.aud
    actors      = { for name, token in cloudflare_zero_trust_access_service_token.research_ops : token.client_id => name }
  }
}

output "backup_bucket" {
  description = "R2 bucket for the Control Plane backups"
  value       = cloudflare_r2_bucket.research_ops_backup.name
}

output "monitor_access" {
  description = "Worker secrets for the external monitor (monitoring/garage): CP_ACCESS_CLIENT_ID and CP_ACCESS_CLIENT_SECRET"
  value = {
    client_id     = cloudflare_zero_trust_access_service_token.research_ops_monitor.client_id
    client_secret = cloudflare_zero_trust_access_service_token.research_ops_monitor.client_secret
    expires_at    = cloudflare_zero_trust_access_service_token.research_ops_monitor.expires_at
  }
  sensitive = true
}

output "meas_tunnel_id" {
  description = "ID of the temporary network measurement Tunnel, or null when it is not created"
  value       = one(values(cloudflare_zero_trust_tunnel_cloudflared.meas)[*].id)
}

output "meas_tunnel_token" {
  description = "Connector token for the temporary network measurement VM; pass it to Ansible via MEAS_CLOUDFLARED_TUNNEL_TOKEN"
  value       = one(values(data.cloudflare_zero_trust_tunnel_cloudflared_token.meas)[*].token)
  sensitive   = true
}

output "meas_hostnames" {
  description = "Public hostnames for the temporary network measurement VM"
  value       = var.meas_hostnames
}

output "sensorpi_tunnel_id" {
  description = "ID of the sensorpi Tunnel, or null when it is not created"
  value       = one(values(cloudflare_zero_trust_tunnel_cloudflared.sensorpi)[*].id)
}

output "sensorpi_tunnel_token" {
  description = "Connector token for cloudflared on the sensorpi Pi; give it to the kit's bootstrap as TUNNEL_TOKEN_FILE"
  value       = one(values(data.cloudflare_zero_trust_tunnel_cloudflared_token.sensorpi)[*].token)
  sensitive   = true
}

output "sensorpi_ssh_hostname" {
  description = "Hostname for cloudflared access ssh to the sensorpi Pi, or null when it is not created"
  value       = var.sensorpi_enabled ? var.sensorpi_ssh_hostname : null
}
