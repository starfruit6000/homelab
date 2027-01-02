resource "cloudflare_dns_record" "gcp_ns" {
  for_each = toset([
    "ns-cloud-b1.googledomains.com",
    "ns-cloud-b2.googledomains.com",
    "ns-cloud-b3.googledomains.com",
    "ns-cloud-b4.googledomains.com",
  ])

  zone_id = data.cloudflare_zones.email.result[0].id
  name    = "gcp.${data.cloudflare_zones.email.name}"
  type    = "NS"
  content = each.value
  ttl     = 1
}
