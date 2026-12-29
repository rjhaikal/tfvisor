terraform {
  required_version = ">= 1.9"

  required_providers {
    libvirt = {
      source = "dmacvicar/libvirt"
      # 0.9 is young and its schema still moves, so upgrade on purpose, not by accident.
      version = "0.9.9"
    }
  }
}

provider "libvirt" {
  uri = var.libvirt_uri
}
