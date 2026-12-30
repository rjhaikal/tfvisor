# Fails the plan with a readable message before anything is created.

locals {
  all_nics   = flatten([for name, v in local.vms : [for nic in v.nics : merge(nic, { vm = name })]])
  static_ips = [for nic in local.all_nics : "${nic.network}/${nic.ip}" if nic.ip != null]
  memory_gib = sum(concat([0], [for v in local.vms : v.memory]))

  allowed_keys = {
    top      = ["host", "images", "networks", "defaults", "vms"]
    host     = ["max_memory_gib", "pool"]
    network  = ["cidr", "mode", "dhcp"]
    defaults = ["user", "image", "vcpus", "memory", "disk", "network", "firmware", "autostart", "dns", "packages", "runcmd"]
    vm       = ["user", "image", "vcpus", "memory", "disk", "extra_disks", "firmware", "boot", "autostart", "running", "dns", "packages", "runcmd", "ip", "nics"]
    nic      = ["network", "ip", "mac"]
  }

  unknown_keys = sort(concat(
    [for k in setsubtract(keys(local.lab), local.allowed_keys.top) : k],
    [for k in setsubtract(keys(try(local.lab.host, {})), local.allowed_keys.host) : "host.${k}"],
    [for k in setsubtract(keys(try(local.lab.defaults, {})), local.allowed_keys.defaults) : "defaults.${k}"],
    flatten([for n, net in try(local.lab.networks, {}) : [for k in setsubtract(keys(net), local.allowed_keys.network) : "networks.${n}.${k}"]]),
    flatten([for n, vm in try(local.lab.vms, {}) : [for k in setsubtract(keys(vm), local.allowed_keys.vm) : "vms.${n}.${k}"]]),
    flatten([for n, vm in try(local.lab.vms, {}) : [for i, nic in try(vm.nics, []) : [for k in setsubtract(keys(nic), local.allowed_keys.nic) : "vms.${n}.nics[${i}].${k}"]]]),
  ))

  defined_names = flatten([
    for doc in local.lab_docs : [for section in try(keys(doc), []) : [for name in try(keys(doc[section]), []) : "${section}.${name}"]]
  ])
  duplicate_names = distinct([for n in local.defined_names : n if length([for m in local.defined_names : m if m == n]) > 1])

  bad_names = [
    for n in concat(keys(local.vms), keys(local.networks)) : n
    if !can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", n))
  ]

  unknown_networks = distinct([for nic in local.all_nics : "${nic.vm}: ${coalesce(nic.network, "(none)")}" if !contains(keys(local.networks), coalesce(nic.network, "(none)"))])
  unknown_images   = distinct([for n, v in local.cloud_vms : "${n}: ${v.image}" if !contains(keys(local.images), v.image)])

  bad_ips = [
    for nic in local.all_nics : "${nic.vm}: ${nic.ip}"
    if nic.ip != null && contains(keys(local.networks), coalesce(nic.network, "(none)")) && !try(
      cidrhost("${nic.ip}/${local.networks[nic.network].prefix}", 0) == cidrhost(local.networks[nic.network].cidr, 0)
      && nic.ip != local.networks[nic.network].gateway,
      false
    )
  ]

  bad_choices = concat(
    [for n, v in local.networks : "networks.${n}.mode: ${v.mode}" if !contains(["nat", "route", "isolated"], v.mode)],
    [for n, v in local.vms : "vms.${n}.firmware: ${v.firmware}" if !contains(["bios", "uefi"], v.firmware)],
    [for n, v in local.vms : "vms.${n}.boot: ${v.boot}" if !contains(["disk", "network"], v.boot)],
  )
}

resource "terraform_data" "validate" {
  lifecycle {
    # Without this, a lab that was moved or misspelled would look like "delete every VM".
    precondition {
      condition     = length(local.lab_files) > 0
      error_message = "No lab found. Create ${local.lab_file} or ${local.lab_dir}/*.yaml, or select another workspace."
    }
    precondition {
      condition     = length(local.duplicate_names) == 0
      error_message = "Defined in more than one file of this lab: ${join(", ", local.duplicate_names)}"
    }
    precondition {
      condition     = length(local.unknown_keys) == 0
      error_message = "Unknown keys in the lab file: ${join(", ", local.unknown_keys)}"
    }
    precondition {
      condition     = length(local.bad_names) == 0
      error_message = "Names may only use a-z, 0-9 and '-': ${join(", ", local.bad_names)}"
    }
    precondition {
      condition     = length(local.bad_choices) == 0
      error_message = "Unsupported value: ${join(", ", local.bad_choices)}"
    }
    precondition {
      condition     = length(local.unknown_networks) == 0
      error_message = "VM uses a network that is not defined: ${join(", ", local.unknown_networks)}"
    }
    precondition {
      condition     = length(local.unknown_images) == 0
      error_message = "VM uses an image that is not defined: ${join(", ", local.unknown_images)}"
    }
    precondition {
      condition     = length(local.bad_ips) == 0
      error_message = "IP is outside its network or equals the gateway: ${join(", ", local.bad_ips)}"
    }
    precondition {
      condition     = length(local.static_ips) == length(distinct(local.static_ips))
      error_message = "The same IP is used twice in one network."
    }
    precondition {
      condition     = length(local.all_nics) == length(distinct([for nic in local.all_nics : nic.mac]))
      error_message = "The same MAC address is used twice."
    }
    precondition {
      condition     = local.max_memory_gib == null || local.memory_gib <= coalesce(local.max_memory_gib, 0)
      error_message = "VMs ask for ${local.memory_gib} GiB of RAM, but host.max_memory_gib is ${coalesce(local.max_memory_gib, 0)}."
    }
    precondition {
      condition     = length(local.cloud_vms) == 0 || length(local.ssh_keys) > 0
      error_message = "No SSH public key found in ${join(", ", var.ssh_public_key_files)}. The VMs would be unreachable."
    }
  }
}
