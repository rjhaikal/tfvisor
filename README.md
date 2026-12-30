# tfvisor

Describe a KVM lab in one YAML file, then `tofu apply` it. There is no generator and no templating step: OpenTofu (or Terraform) reads the YAML directly.

```yaml
images:
  ubuntu-24.04: /data/images/ubuntu-24.04.img
networks:
  net-lab: { cidr: 10.10.10.0/24 }
defaults: { image: ubuntu-24.04, network: net-lab }
vms:
  cp1:     { vcpus: 4, memory: 8, disk: 50, ip: 10.10.10.11 }
  worker1: { vcpus: 8, memory: 16, disk: 100, ip: 10.10.10.21 }
```

## Requirements

- A Linux host with KVM and libvirt. Only Ubuntu 24.04 has been tested, for the host and for the VMs.
- OpenTofu or Terraform 1.9+.
- A libvirt storage pool named `vms` (change it with `host.pool`), and your user in the `libvirt` group.

## Quick start

```bash
sudo scripts/get-image.sh            # Ubuntu 24.04 cloud image, checksum verified
tofu init
tofu workspace new demo              # workspace name = labs/<name>.yaml
tofu apply
ssh ubuntu@10.10.20.10
```

Every key in `~/.ssh/authorized_keys` on the host can log in to the VMs. Password login is off.

**One workspace is one lab, with its own state.** `labs/demo.yaml` belongs to workspace `demo`, so applying one lab can never delete another.

A bigger lab can be a folder. Workspace `shop` reads every YAML file in `labs/shop/` and merges them:

```
labs/shop/network.yaml    # images, networks, defaults
labs/shop/web.yaml        # vms: ...
labs/shop/db.yaml         # vms: ...
```

VM names, network names and subnets must be unique across all labs, because they share one libvirt host. A clash fails the apply and leaves the other lab alone.

## Lab file

Memory is in GiB and disk size is in GiB. Unknown keys are rejected, so a typo fails the plan.

| Key | Default | Meaning |
|---|---|---|
| `host.max_memory_gib` | no limit | The plan fails when the VMs of this lab ask for more. Other labs are not counted |
| `host.pool` | `vms` | Storage pool for all disks |
| `images.<name>` | | Path of a qcow2 cloud image on the host |
| `networks.<name>.cidr` | required | The host takes the first address as gateway |
| `networks.<name>.mode` | `nat` | `nat`, `route` or `isolated` |
| `networks.<name>.dhcp` | `false` | Leases come from the upper half of the subnet |

Each VM takes these keys. The ones marked * can also be set under `defaults`.

| Key | Default | Meaning |
|---|---|---|
| `image`* | | Name from `images`, or `none` for a blank disk |
| `vcpus`*, `memory`*, `disk`* | 2, 2, 20 | Size |
| `extra_disks` | `[]` | Sizes of extra disks, for example `[50, 50]` |
| `network`* and `ip` | | Short form for a VM with one NIC |
| `nics` | | List of `{ network, ip, mac }`. The first NIC gets the default route |
| `firmware`* | `bios` | `bios` or `uefi` |
| `boot` | `disk` | `disk`, or `network` to try PXE first |
| `autostart`* | `false` | Start together with the host |
| `running` | `true` | Power state. Not managed for `image: none`, see below |
| `user`* | `ubuntu` | Login user with passwordless sudo |
| `dns`*, `packages`*, `runcmd`* | public DNS, `qemu-guest-agent`, none | Passed to cloud-init |

[`labs/platform.yaml`](labs/platform.yaml) is a full example: a control VM, a six-node Kubernetes cluster, three fake bare-metal servers and a network lab on one 128 GB host.

### Fake bare metal

`image: none` with `boot: network` gives an empty UEFI machine that waits for PXE. tfvisor does not manage its power state, so sushy-tools (Redfish) or Metal3 can switch it on and off without causing drift.

## Daily use

| Task | Command |
|---|---|
| Add a VM | Add a line, then `tofu apply` |
| Rebuild one VM (**erases its disk**) | `tofu apply -replace='libvirt_volume.root["cp1"]'` |
| Serial console | `virsh console cp1`, leave with `Ctrl+]` |
| Remove the lab | `tofu destroy` |

What happens when you change an existing VM:

| Change | Result |
|---|---|
| `vcpus`, `memory`, `firmware`, `boot` | The VM shuts down cleanly (forced after 2 minutes), is updated and starts again |
| A new entry in `nics` | Same, but the new NIC stays down until you configure it inside the VM or rebuild the VM |
| `ip`, `user`, `packages`, `runcmd`, `disk`, `image` | Nothing, until you rebuild the VM |
| A new entry in `extra_disks` | The disk is created, and the VM restarts with it. Add new entries at the end |
| A removed entry in `extra_disks` | The **last** disk is deleted, whichever entry you removed |
| A disk attached with `virsh attach-disk` | Detached again the next time tfvisor updates the VM. The file stays in the pool |
| `cidr` of a network | The network is replaced, and running VMs lose their connection. Destroy the lab first |

After a host reboot, the plan wants to add `libvirt_cloudinit_disk` resources. That is harmless: the provider keeps those files in `/tmp`. The VMs are not touched.

## Tuning

- **CPU:** `host-passthrough`, so nested virtualization works when the host allows it.
- **Disk:** virtio, `cache=none`, `io=native`. `discard=unmap` returns space to the host after `fstrim`.
- **Memory:** free page reporting returns memory that a VM no longer uses.
- **Network:** NICs are matched by a stable MAC address and always named `eth0`, `eth1` and so on.
- **Access:** SSH keys only. VNC listens on the host's localhost only.

## Tests

```bash
tofu test     # no libvirt needed, the provider is mocked
```

## License

MIT
