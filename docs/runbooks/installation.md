# Installation

Run the commands as `root` in Bash. For `dogs` and `echoes`, start on the NixOS
live ISO. For local VMs, start in the guest, inspect the disks, then skip to
[ZFS setup](#zfs-pool-and-keyfile-setup). QEMU supplies the VM's ext4 root.

## Inspect disks

<!-- test:inspect-disks -->
```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
ls -l /dev/disk/by-id/
```

On bare metal, match the OS disk by serial and check its WWN against every
`tank` member. An ATA alias and a WWN alias can identify the same drive.
Stop if you cannot positively identify the OS disk.

## Encrypted root on bare metal

### 1. Check the route to Tang on the live ISO

<!-- test:check-tang -->
```bash
(
  set -e
  ip route get "${TANG_HOST:-10.5.137.3}"
  curl -fsS "http://${TANG_HOST:-10.5.137.3}:7500/adv" -o /dev/null
  lspci -nnk | grep -A3 -i ethernet
)
```

Check that the route uses the management interface. In `nixos/hosts/dogs.nix`
or `nixos/hosts/echoes.nix`, set `homelab.osDisk` to the verified whole-disk
`/dev/disk/by-id/ata-…` or `/dev/disk/by-id/nvme-…` path. Add the management
NIC driver to `boot.initrd.availableKernelModules` if it is modular. The initrd
uses DHCP and ignores the private DAC link.

### 2. Check the encrypted root before enrollment

Once disko has formatted and mounted the OS disk at `/mnt`, stay on the live
ISO. Keep the LUKS passphrase for recovery. Confirm that mapper `root` points
to `disk-os-luks` on the OS disk you identified above.

<!-- test:inspect-root -->
```bash
(
  set -e
  lsblk -s -o NAME,TYPE,SERIAL,WWN /dev/disk/by-partlabel/disk-os-luks
  cryptsetup isLuks --type luks2 /dev/disk/by-partlabel/disk-os-luks
  cryptsetup status root
)
```

### 3. Get the signing key on the Tang server

From a trusted console on the Tang server, copy the SHA-256 thumbprint of
the active signing key.

<!-- test:tang-show-keys -->
```bash
tang-show-keys 7500
```

### 4. Bind the OS disk on the installer

Return to the live ISO. Run this once for a fresh installation with `clevis`
available. Paste the thumbprint, then enter the existing LUKS passphrase.
Clevis verifies the server key and stores the binding in the LUKS2 header.

<!-- test:bind-clevis -->
```bash
(
  set -eu
  read -r -p "Tang signing key thumbprint: " thp
  [[ "$thp" =~ ^[A-Za-z0-9_-]{43}$ ]] || { echo "Invalid SHA-256 thumbprint" >&2; exit 1; }
  url="http://${TANG_HOST:-10.5.137.3}:7500"
  clevis luks bind -d /dev/disk/by-partlabel/disk-os-luks tang \
    "{\"url\":\"$url\",\"thp\":\"$thp\"}"
)
```

### 5. Verify the binding before and after boot

Check for a `tang` entry with the expected URL before leaving the installer.

<!-- test:verify-clevis -->
```bash
clevis luks list -d /dev/disk/by-partlabel/disk-os-luks
```

Finish installing NixOS and boot from the OS disk with console access. Verify
that the host unlocks without input, then repeat the command above. If prompted
for a passphrase, use the recovery passphrase and check the initrd driver, DHCP
and route to Tang before rebooting again.

## ZFS pool and keyfile setup

On the installed host or local VM, repeat [disk inspection](#inspect-disks)
before selecting the pool devices.

### 1. Create keyfile

<!-- test:create-keyfile -->
```bash
(
  set -eC
  umask 077
  systemd-ask-password "ZFS tank passphrase" > /root/tank_keyfile
)
```

### 2. Create or import `tank`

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

### 3. Reboot and verify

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
