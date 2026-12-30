variable "lab_file" {
  description = "Path to the lab YAML. Defaults to labs/<workspace>.yaml and labs/<workspace>/*.yaml, so every lab has its own state."
  type        = string
  default     = null
}

variable "libvirt_uri" {
  description = "libvirt connection URI."
  type        = string
  default     = "qemu:///system"
}

variable "ssh_public_key_files" {
  description = "Files with the public keys allowed to log in to every VM."
  type        = list(string)
  default     = ["~/.ssh/authorized_keys"]
}

variable "domain_type" {
  description = "kvm on real hardware. qemu runs without KVM and is only useful for tests."
  type        = string
  default     = "kvm"

  validation {
    condition     = contains(["kvm", "qemu"], var.domain_type)
    error_message = "domain_type must be kvm or qemu."
  }
}

variable "cpu_mode" {
  description = "host-passthrough gives VMs the real CPU, nested virtualization included."
  type        = string
  default     = "host-passthrough"
}
