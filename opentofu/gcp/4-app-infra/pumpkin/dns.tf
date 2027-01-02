resource "google_dns_record_set" "pumpkin_status" {
  project      = local.dns_zone.project
  managed_zone = local.dns_zone.name
  name         = "status.mc.${local.dns_zone.dns_name}"
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["ghs.googlehosted.com."]
}

resource "google_dns_record_set" "pumpkin_srv" {
  project      = local.dns_zone.project
  managed_zone = local.dns_zone.name
  name         = "_minecraft._tcp.mc.${local.dns_zone.dns_name}"
  type         = "SRV"
  ttl          = 300
  rrdatas      = ["0 5 30565 mc.${local.dns_zone.dns_name}"]
}

resource "google_dns_record_set" "pumpkin_a" {
  project      = local.dns_zone.project
  managed_zone = local.dns_zone.name
  name         = "mc.${local.dns_zone.dns_name}"
  type         = "A"
  ttl          = 60
  rrdatas      = ["34.159.192.116"]

  lifecycle {
    ignore_changes = [rrdatas]
  }
}
