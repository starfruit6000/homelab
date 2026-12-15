# Installation

Run as `root` on the target host.

## Encrypted OS disk on bare metal

Skip this section for the local VMs. The QEMU launcher supplies their ext4 root.

Before running disko on `dogs` or `echoes`, use the live ISO to check the hardware.

```bash
lsblk -d -o NAME,SIZE,MODEL,SERIAL,WWN
ls -l /dev/disk/by-id/
ip route get 10.5.137.3
lspci -nnk | grep -A3 -i ethernet
```

1. Match the dedicated OS disk by model and serial. Check its WWN against every
   `tank` member, since an ATA alias can point at the same disk as a WWN alias.
   Replace `homelab.osDisk` in the host file with the whole disk's
   `/dev/disk/by-id/ata-…` or `/dev/disk/by-id/nvme-…` path. Stop if the identity
   is uncertain.
2. Identify the management interface on the route to Tang. Include its kernel
   driver in the host's `boot.initrd.availableKernelModules` if it is modular.
   The initrd uses DHCP and ignores the private DAC link when waiting for a network.
3. Keep the installation passphrase for recovery. After installing, use it for
   the first boot. Verify that `disk-os-luks` belongs to the OS disk before
   [enrolling Tang](https://manpages.debian.org/testing/clevis-luks/clevis-luks-bind.1.en.html).
   Check the advertised signing key against a trusted fingerprint before accepting.

```bash
lsblk -s -o NAME,TYPE,SERIAL,WWN /dev/disk/by-partlabel/disk-os-luks
clevis luks bind -d /dev/disk/by-partlabel/disk-os-luks tang '{"url":"http://10.5.137.3:7500"}'
clevis luks list -d /dev/disk/by-partlabel/disk-os-luks
```

Reboot with console access and verify unattended unlock. The LUKS2 header holds
the binding. Changing the Tang URL requires updating the binding on each host.

## ZFS pool and keyfile setup

### 1. Inspect disks

<!-- test:inspect-disks -->
```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
ls -l /dev/disk/by-id/
```

### 2. Create keyfile

<!-- test:create-keyfile -->
```bash
(
  set -eC
  umask 077
  systemd-ask-password "ZFS tank passphrase" > /root/tank_keyfile
)
```

### 3. Create or import `tank`

Set `TANK_VDEV` for a fresh pool:

```bash
# Local VM
TANK_VDEV=(/dev/disk/by-id/virtio-tank-$(hostname))

# Bare metal
TANK_VDEV=(
  raidz2
  /dev/disk/by-id/wwn-<disk-1>
  /dev/disk/by-id/wwn-<disk-2>
  ...
)
```

Create the encrypted pool and `tank/v3` dataset:

<!-- test:create-pool -->
```bash
(
  set -euo pipefail
  test -s /root/tank_keyfile
  test "${#TANK_VDEV[@]}" -gt 0

  zpool create \
    -o ashift=12 \
    -O compression=lz4 \
    -O encryption=aes-256-gcm \
    -O keyformat=passphrase \
    -O keylocation=file:///root/tank_keyfile \
    tank "${TANK_VDEV[@]}"

  zfs create tank/v3
)
```

Or import an existing pool:

```bash
zpool import -f tank
zfs load-key tank
zfs mount -a
```

### 4. Reboot and verify

After rebooting:

<!-- test:verify-pool -->
```bash
systemctl is-active zfs-import-tank.service
systemctl is-active zfs-mount.service
zpool status tank
zfs get -r encryption,encryptionroot,keystatus,keyformat,keylocation tank
zfs load-key -n tank
```

```bash
systemctl status rke2-server.service
kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml get nodes
```
