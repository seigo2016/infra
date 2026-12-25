# Cloudflare edge for the sensorpi Raspberry Pi (the dedicated rig of the sensor-sharing
# experiments in seigo2016/sensorpi): one remotely managed Tunnel with a single SSH route to the
# Pi's own sshd, its DNS record and the Access application in front of it. Opt-in with
# sensorpi_enabled, so setting it to false removes the whole edge when the experiments end.
#
# The Pi installs cloudflared with the token from the sensitive output sensorpi_tunnel_token
# (sensorpi kit: TUNNEL_TOKEN_FILE=... setup/bootstrap.sh, step 3b). Clients connect with
# `cloudflared access ssh --hostname <sensorpi_ssh_hostname>` (kit/mac/ssh_config.example).
# Access admits people only (the account policy in sensorpi_people_policy_id); no service
# tokens, so nothing non-interactive can reach the Pi through the edge. sshd stays key-only.
locals {
  sensorpi_instances = var.sensorpi_enabled ? { "pi" = true } : {}
}

resource "random_bytes" "sensorpi_tunnel_secret" {
  for_each = local.sensorpi_instances

  length = 32
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "sensorpi" {
  for_each = local.sensorpi_instances

  account_id    = var.cloudflare_account_id
  name          = var.sensorpi_tunnel_name
  config_src    = "cloudflare"
  tunnel_secret = random_bytes.sensorpi_tunnel_secret[each.key].base64
}

data "cloudflare_zero_trust_access_policy" "sensorpi_people" {
  for_each = local.sensorpi_instances

  account_id = var.cloudflare_account_id
  policy_id  = var.sensorpi_people_policy_id
}

resource "cloudflare_zero_trust_access_application" "sensorpi_ssh" {
  for_each = local.sensorpi_instances

  account_id = var.cloudflare_account_id
  name       = "sensorpi ssh"
  type       = "self_hosted"
  domain     = var.sensorpi_ssh_hostname

  destinations = [
    {
      type = "public"
      uri  = var.sensorpi_ssh_hostname
    },
  ]

  app_launcher_visible = false
  session_duration     = "24h"

  policies = [
    { id = var.sensorpi_people_policy_id, precedence = 1 },
  ]

  # The policy is shared and edited in the dashboard: refuse to attach it unless it is still a
  # reusable Allow policy (a Bypass or Service Auth policy would open SSH to more than people).
  lifecycle {
    precondition {
      condition     = length(var.sensorpi_people_policy_id) > 0
      error_message = "Set sensorpi_people_policy_id (a reusable Access policy that admits only the owner) when sensorpi_enabled is true."
    }
    precondition {
      condition     = data.cloudflare_zero_trust_access_policy.sensorpi_people[each.key].decision == "allow" && data.cloudflare_zero_trust_access_policy.sensorpi_people[each.key].reusable == true
      error_message = "sensorpi_people_policy_id must be a reusable Access policy with decision allow."
    }
  }
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "sensorpi" {
  for_each = local.sensorpi_instances

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.sensorpi[each.key].id

  # Route traffic only once Access guards the hostname.
  depends_on = [cloudflare_zero_trust_access_application.sensorpi_ssh]

  config = {
    ingress = [
      {
        hostname = var.sensorpi_ssh_hostname
        service  = "ssh://localhost:22"
        # As for research-ops: cloudflared itself refuses connections without a valid Access
        # token for this application (Cf-Access-Jwt-Assertion, added by the edge), so the Pi
        # stays closed even if the Access application is removed. If the first ssh fails with
        # a websocket "bad handshake", look for AccessJWTValidator in the Pi's cloudflared log.
        origin_request = {
          access = {
            required  = true
            team_name = var.cloudflare_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.sensorpi_ssh[each.key].aud]
          }
        }
      },
      {
        service = "http_status:404"
      },
    ]
  }
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "sensorpi" {
  for_each = local.sensorpi_instances

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.sensorpi[each.key].id
}

resource "cloudflare_dns_record" "sensorpi_ssh" {
  for_each = local.sensorpi_instances

  zone_id = var.cloudflare_zone_id
  name    = var.sensorpi_ssh_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.sensorpi[each.key].id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "sensorpi Raspberry Pi SSH (Cloudflare Tunnel). Managed by terraform/cloudflare."

  depends_on = [cloudflare_zero_trust_access_application.sensorpi_ssh]
}
