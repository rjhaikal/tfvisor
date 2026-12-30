# Reads the lab YAML and turns it into complete, defaulted objects.
# Everything after this file works on local.networks and local.vms only.

locals {
  # A lab is one file, labs/<workspace>.yaml, or a folder, labs/<workspace>/*.yaml.
  lab_file = coalesce(var.lab_file, "${path.root}/labs/${terraform.workspace}.yaml")
  lab_dir  = trimsuffix(local.lab_file, ".yaml")
  lab_files = concat(
    fileexists(local.lab_file) ? [local.lab_file] : [],
    [for f in sort(fileset(local.lab_dir, "*.yaml")) : "${local.lab_dir}/${f}"],
  )

  # Every file may hold any part of the lab. Sections with the same name are merged.
  # A file with only comments is not valid YAML for yamldecode, so it counts as empty.
  lab_docs = [for f in local.lab_files : yamldecode(can(regex("(?m)^\\s*[^#\\s]", file(f))) ? file(f) : "{}")]
  lab = {
    for section in distinct(flatten([for doc in local.lab_docs : try(keys(doc), [])])) :
    section => merge([for doc in local.lab_docs : try(doc[section], {})]...)
  }

  max_memory_gib = try(local.lab.host.max_memory_gib, null)
  pool           = try(local.lab.host.pool, "vms")
  images         = try(local.lab.images, {})

  defaults = merge({
    user      = "ubuntu"
    image     = null
    vcpus     = 2
    memory    = 2
    disk      = 20
    network   = null
    firmware  = "bios"
    autostart = false
    dns       = ["1.1.1.1", "8.8.8.8"]
    packages  = ["qemu-guest-agent"]
    runcmd    = []
  }, try(local.lab.defaults, {}))

  networks = {
    for name, n in try(local.lab.networks, {}) : name => {
      cidr    = n.cidr
      mode    = try(n.mode, "nat")
      dhcp    = try(n.dhcp, false)
      gateway = cidrhost(n.cidr, 1)
      prefix  = tonumber(split("/", n.cidr)[1])
    }
  }

  vms = {
    for name, v in try(local.lab.vms, {}) : name => {
      # "image: none" gives a blank disk, for machines that install their OS over the network.
      image       = try(v.image, local.defaults.image) == "none" ? null : try(v.image, local.defaults.image)
      user        = try(v.user, local.defaults.user)
      vcpus       = try(v.vcpus, local.defaults.vcpus)
      memory      = try(v.memory, local.defaults.memory)
      disk        = try(v.disk, local.defaults.disk)
      extra_disks = try(v.extra_disks, [])
      firmware    = try(v.firmware, local.defaults.firmware)
      boot        = try(v.boot, "disk")
      autostart   = try(v.autostart, local.defaults.autostart)
      dns         = try(v.dns, local.defaults.dns)
      packages    = try(v.packages, local.defaults.packages)
      runcmd      = try(v.runcmd, local.defaults.runcmd)

      # null = tfvisor never touches the power state. Blank machines default to that,
      # because Redfish/IPMI tools such as sushy-tools or Metal3 own their power button.
      running = try(v.running, try(v.image, local.defaults.image) == "none" ? null : true)

      nics = [
        for i, nic in try(v.nics, [{ network = local.defaults.network, ip = try(v.ip, null) }]) : {
          name    = "eth${i}"
          network = try(nic.network, local.defaults.network)
          ip      = try(nic.ip, null)
          # Stable and unique per lab, VM and NIC. 52:54:00 is the QEMU prefix.
          # Copied from the network. The fallback keeps errors for unknown networks readable.
          net = try(local.networks[try(nic.network, local.defaults.network)], { prefix = 24, gateway = "", mode = "", dhcp = false })
          mac = try(lower(nic.mac), format("52:54:00:%s", join(":", regexall("..", substr(md5("${terraform.workspace}/${name}/${i}"), 0, 6)))))
        }
      ]
    }
  }

  cloud_vms = { for name, v in local.vms : name => v if v.image != null }

  extra_disks = merge([
    for name, v in local.vms : {
      for i, size in v.extra_disks : "${name}/${i}" => { vm = name, index = i, size = size }
    }
  ]...)

  ssh_keys = distinct(compact(flatten([
    for f in var.ssh_public_key_files : [
      for line in split("\n", try(file(pathexpand(f)), "")) : trimspace(line)
      if !startswith(trimspace(line), "#")
    ]
  ])))
}
