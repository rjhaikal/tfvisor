resource "libvirt_domain" "this" {
  for_each = local.vms

  name        = each.key
  type        = var.domain_type
  vcpu        = each.value.vcpus
  memory      = each.value.memory
  memory_unit = "GiB"
  running     = each.value.running
  autostart   = each.value.autostart

  # Changing a VM needs a restart. The provider gives the guest 30 seconds to shut down
  # before it cuts the power, which is short for a busy etcd or database node.
  update = each.value.image == null ? null : { shutdown = { timeout = 120 } }

  cpu      = { mode = var.cpu_mode }
  features = { acpi = true, apic = {} }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    firmware     = each.value.firmware == "uefi" ? "efi" : null
    boot_devices = [for d in each.value.boot == "network" ? ["network", "hd"] : ["hd"] : { dev = d }]
  }

  devices = {
    disks = concat(
      [
        for i, volume in concat(
          [libvirt_volume.root[each.key]],
          [for j, _ in each.value.extra_disks : libvirt_volume.extra["${each.key}/${j}"]],
          ) : {
          source = { file = { file = volume.path } }
          target = { dev = "vd${substr("abcdefghijklmnopqrstuvwxyz", i, 1)}", bus = "virtio" }
          driver = {
            name = "qemu"
            type = "qcow2"
            # Skip the host page cache: no double caching, and the RAM stays with the VMs.
            cache = "none"
            io    = "native"
            # fstrim inside the VM gives the space back to the host.
            discard = "unmap"
          }
        }
      ],
      each.value.image == null ? [] : [{
        device    = "cdrom"
        read_only = true
        source    = { file = { file = libvirt_volume.seed[each.key].path } }
        target    = { dev = "sda", bus = "sata" }
        driver    = { name = "qemu", type = "raw" }
      }],
    )

    interfaces = [
      for nic in each.value.nics : {
        mac    = { address = nic.mac }
        model  = { type = "virtio" }
        source = { network = { network = try(libvirt_network.this[nic.network].name, "") } }
      }
    ]

    # Memory the guest frees goes back to the host, so idle VMs cost less than they are given.
    mem_balloon = { model = "virtio", free_page_reporting = "on" }
    rngs        = [{ model = "virtio", backend = { random = "/dev/urandom" } }]

    # virsh console, virsh shutdown/domifaddr, and VNC on localhost only.
    consoles = [{ target = { type = "serial", port = 0 } }]
    channels = [{
      source = { unix = {} }
      target = { virt_io = { name = "org.qemu.guest_agent.0" } }
    }]
    graphics = [{ vnc = { auto_port = true, listen = "127.0.0.1" } }]
    videos   = [{ model = { type = "vga" } }]
  }

  lifecycle {
    # Rebuild a VM with one command: tofu apply -replace='libvirt_volume.root["name"]'
    replace_triggered_by = [libvirt_volume.root[each.key]]
  }
}
