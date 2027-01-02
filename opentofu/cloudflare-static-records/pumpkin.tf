resource "cloudflare_dns_record" "pumpkin_srv" {
  zone_id = data.cloudflare_zones.email.result[0].id
  name    = "_minecraft._tcp.mc.${data.cloudflare_zones.email.name}"
  type    = "SRV"
  ttl     = 1

  data = {
    priority = 0
    weight   = 5
    port     = 30565
    target   = "mc.${data.cloudflare_zones.email.name}"
  }
}

resource "cloudflare_dns_record" "pumpkin_status" {
  zone_id = data.cloudflare_zones.email.result[0].id
  name    = "status.mc.gcp.${data.cloudflare_zones.email.name}"
  type    = "CNAME"
  content = "ghs.googlehosted.com"
  proxied = false
  ttl     = 1
}
