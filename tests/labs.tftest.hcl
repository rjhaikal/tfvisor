mock_provider "libvirt" {}

variables {
  ssh_public_key_files = ["tests/fixtures/authorized_keys"]
}

run "demo_lab" {
  command = plan
  variables {
    lab_file = "labs/demo.yaml"
  }
  assert {
    condition     = libvirt_domain.this["demo1"].cpu.mode == "host-passthrough"
    error_message = "VMs must get the real CPU by default."
  }
}

run "platform_lab" {
  command = plan
  variables {
    lab_file = "labs/platform.yaml"
  }
  assert {
    condition     = length(libvirt_domain.this) == 11 && output.memory_gib == 116
    error_message = "The platform lab must be 11 VMs and 116 GiB."
  }
}

run "features" {
  command = plan
  variables {
    lab_file = "tests/fixtures/features.yaml"
  }
  assert {
    condition     = length(libvirt_domain.this["app"].devices.disks) == 3
    error_message = "app needs a root disk, one extra disk and the cloud-init seed."
  }
  assert {
    condition = (
      yamldecode(libvirt_cloudinit_disk.this["app"].network_config).ethernets.eth1.dhcp4 == true
      && !can(yamldecode(libvirt_cloudinit_disk.this["app"].network_config).ethernets.eth1.routes)
    )
    error_message = "The second NIC must use DHCP and must not add a default route."
  }
  assert {
    condition     = yamldecode(trimprefix(libvirt_cloudinit_disk.this["app"].user_data, "#cloud-config\n")).ssh_pwauth == false
    error_message = "Password login must stay off."
  }
  assert {
    condition = (
      libvirt_domain.this["metal"].running == null
      && libvirt_domain.this["metal"].os.firmware == "efi"
      && libvirt_domain.this["metal"].os.boot_devices[0].dev == "network"
      && libvirt_domain.this["metal"].devices.interfaces[0].mac.address == "52:54:00:aa:bb:cc"
      && length(libvirt_domain.this["metal"].devices.disks) == 1
    )
    error_message = "metal must be a blank UEFI machine that boots from the network."
  }
  assert {
    condition     = libvirt_network.this["net-b"].forward == null && libvirt_network.this["net-b"].ips[0].dhcp.ranges[0].start == "10.0.1.128"
    error_message = "net-b must be isolated with DHCP in the upper half."
  }
}

run "folder_lab" {
  command = plan
  variables {
    lab_file = "tests/fixtures/folder.yaml"
  }
  assert {
    condition     = join(",", keys(libvirt_domain.this)) == "db1,web1" && join(",", keys(libvirt_network.this)) == "net-a,net-b"
    error_message = "A folder lab must merge the VMs and networks of all its files."
  }
}
