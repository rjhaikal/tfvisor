resource "libvirt_cloudinit_disk" "this" {
  for_each = local.cloud_vms

  name = "${each.key}-seed"

  meta_data = yamlencode({
    instance-id    = each.key
    local-hostname = each.key
  })

  user_data = "#cloud-config\n${yamlencode(merge(
    {
      hostname     = each.key
      ssh_pwauth   = false
      disable_root = true
      users = [{
        name                = each.value.user
        shell               = "/bin/bash"
        sudo                = "ALL=(ALL) NOPASSWD:ALL"
        lock_passwd         = true
        ssh_authorized_keys = local.ssh_keys
      }]
    },
    { for k, v in { package_update = true, packages = each.value.packages } : k => v if length(each.value.packages) > 0 },
    { for k, v in { runcmd = each.value.runcmd } : k => v if length(each.value.runcmd) > 0 },
  ))}"

  # NICs are matched by MAC address, never by guessed names such as ens3.
  network_config = yamlencode({
    version = 2
    ethernets = {
      for i, nic in each.value.nics : nic.name => merge(
        {
          match    = { macaddress = nic.mac }
          set-name = nic.name
          dhcp4    = nic.ip == null && nic.net.dhcp
        },
        { for k, v in { addresses = ["${coalesce(nic.ip, "-")}/${nic.net.prefix}"] } : k => v if nic.ip != null },
        # Only the first NIC gets the default route and DNS.
        {
          for k, v in {
            routes      = [{ to = "0.0.0.0/0", via = nic.net.gateway }]
            nameservers = { addresses = each.value.dns }
          } : k => v if i == 0 && nic.ip != null && nic.net.mode != "isolated"
        },
      )
    }
  })
}

resource "libvirt_volume" "seed" {
  for_each = local.cloud_vms

  name   = "${each.key}-seed.iso"
  pool   = local.pool
  create = { content = { url = libvirt_cloudinit_disk.this[each.key].path } }

  lifecycle {
    # cloud-init only runs on first boot, and the provider keeps its ISO in /tmp, which a
    # host reboot empties. Without this, both cases would replace the seed of a healthy VM.
    ignore_changes       = [create]
    replace_triggered_by = [libvirt_volume.root[each.key]]
  }
}
