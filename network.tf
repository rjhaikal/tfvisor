resource "libvirt_network" "this" {
  for_each = local.networks

  name      = each.key
  autostart = true

  # An isolated network has no forward element at all.
  forward = each.value.mode == "isolated" ? null : { mode = each.value.mode }

  ips = [{
    address = each.value.gateway
    prefix  = each.value.prefix

    # The upper half of the subnet, so leases never collide with low static IPs.
    dhcp = each.value.dhcp ? {
      ranges = [{
        start = cidrhost(each.value.cidr, pow(2, 31 - each.value.prefix))
        end   = cidrhost(each.value.cidr, -2)
      }]
    } : null
  }]

  depends_on = [terraform_data.validate]
}
