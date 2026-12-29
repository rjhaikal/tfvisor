locals {
  gib = 1024 * 1024 * 1024
}

# Copy-on-write disk on top of the cloud image, or a blank disk for netboot machines.
resource "libvirt_volume" "root" {
  for_each = local.vms

  name     = "${each.key}.qcow2"
  pool     = local.pool
  capacity = each.value.disk * local.gib
  target   = { format = { type = "qcow2" } }

  backing_store = each.value.image == null ? null : {
    path   = lookup(local.images, each.value.image, "")
    format = { type = "qcow2" }
  }

  lifecycle {
    # The provider cannot change a volume in place. A failed attempt would still take the VM
    # down with it (replace_triggered_by in vms.tf), so new values only count on a rebuild.
    ignore_changes = [capacity, backing_store]
  }

  depends_on = [terraform_data.validate]
}

resource "libvirt_volume" "extra" {
  for_each = local.extra_disks

  name     = "${each.value.vm}-data${each.value.index + 1}.qcow2"
  pool     = local.pool
  capacity = each.value.size * local.gib
  target   = { format = { type = "qcow2" } }

  lifecycle {
    ignore_changes = [capacity]
  }

  depends_on = [terraform_data.validate]
}
