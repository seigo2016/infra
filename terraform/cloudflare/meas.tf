# Cloudflare edge for the temporary network measurement VM. All resources are
# opt-in so setting meas_enabled to false removes the whole disposable edge.
locals {
  meas_instances = var.meas_enabled ? { "meas" = true } : {}
  meas_routes    = var.meas_enabled ? var.meas_hostnames : {}
}

resource "random_bytes" "meas_tunnel_secret" {
  for_each = local.meas_instances

  length = 32
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "meas" {
  for_each = local.meas_instances

  account_id    = var.cloudflare_account_id
  name          = var.meas_tunnel_name
  config_src    = "cloudflare"
  tunnel_secret = random_bytes.meas_tunnel_secret[each.key].base64
}

resource "cloudflare_zero_trust_access_policy" "meas_allowed_ips" {
  for_each = local.meas_instances

  account_id = var.cloudflare_account_id
  name       = "meas allowed IPs"
  decision   = "bypass"

  lifecycle {
    precondition {
      condition     = length(var.meas_allowed_ips) > 0
      error_message = "Set TF_VAR_meas_allowed_ips when meas_enabled is true."
    }
  }

  # Bypass applies only to these source CIDRs. Every other source remains
  # denied by Access's default-deny behavior.
  include = [
    for cidr in var.meas_allowed_ips : {
      ip = {
        ip = cidr
      }
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "meas" {
  for_each = local.meas_routes

  account_id = var.cloudflare_account_id
  name       = "meas ${each.key}"
  type       = "self_hosted"
  domain     = each.value

  destinations = [
    {
      type = "public"
      uri  = each.value
    },
  ]

  app_launcher_visible = false
  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.meas_allowed_ips["meas"].id
      precedence = 1
    },
  ]
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "meas" {
  for_each = local.meas_instances

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.meas[each.key].id

  lifecycle {
    precondition {
      condition     = alltrue([for name in keys(local.meas_routes) : contains(keys(var.meas_origin_services), name)])
      error_message = "Set TF_VAR_meas_origin_services with one loopback origin per meas_hostnames key."
    }
  }

  # The origins listen only on loopback. Do not configure cloudflared Access
  # origin checks here: the IP-scoped Bypass policy intentionally has no JWT.
  config = {
    ingress = concat(
      [
        for name, hostname in local.meas_routes : {
          hostname = hostname
          service  = var.meas_origin_services[name]
        }
      ],
      [{ service = "http_status:404" }],
    )
  }

  depends_on = [cloudflare_zero_trust_access_application.meas]
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "meas" {
  for_each = local.meas_instances

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.meas[each.key].id
}

resource "cloudflare_dns_record" "meas" {
  for_each = local.meas_routes

  zone_id = var.cloudflare_zone_id
  name    = each.value
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.meas["meas"].id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "Temporary network measurement VM (Cloudflare Tunnel). Managed by terraform/cloudflare."

  depends_on = [cloudflare_zero_trust_access_application.meas]
}
