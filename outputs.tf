output "vms" {
  description = "What was created, and how to reach it."
  value = {
    for name, v in local.vms : name => {
      ips = [for nic in v.nics : nic.ip if nic.ip != null]
      mac = v.nics[0].mac
      ssh = v.image != null && v.nics[0].ip != null ? "ssh ${v.user}@${v.nics[0].ip}" : null
    }
  }
}

output "memory_gib" {
  description = "RAM given to all VMs in this lab."
  value       = local.memory_gib
}
