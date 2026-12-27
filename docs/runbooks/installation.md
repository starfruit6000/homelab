# Installation

Run as `root` in Bash. Local VMs skip to [ZFS setup](#zfs-pool-and-keyfile-setup) after disk inspection.

## Inspect disks

<!-- test:inspect-disks -->
```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
ls -l /dev/disk/by-id/
```

## Encrypted root on bare metal

### 1. Live ISO: Tang connectivity and NIC driver

<!-- test:check-tang -->
```bash
(
  set -e
  ip route get "${TANG_HOST:-10.5.137.3}"
  curl -fsS "http://${TANG_HOST:-10.5.137.3}:7500/adv" -o /dev/null
  lspci -nnk | grep -A3 -i ethernet
)
```

In `nixos/hosts/<host>.nix`, set `homelab.osDisk` to the whole-disk ATA or NVMe
by-id path. Exclude `tank` members by WWN. Add the management NIC driver to
`boot.initrd.availableKernelModules` if modular.

### 2. Live ISO: verify LUKS2 after disko

<!-- test:inspect-root -->
```bash
(
  set -e
  lsblk -s -o NAME,TYPE,SERIAL,WWN /dev/disk/by-partlabel/disk-os-luks
  cryptsetup isLuks --type luks2 /dev/disk/by-partlabel/disk-os-luks
  cryptsetup status root
)
```

### 3. Tang server: signing key thumbprint

<!-- test:tang-show-keys -->
```bash
tang-show-keys 7500
```

### 4. Live ISO: bind root to Tang

Keep the LUKS passphrase for recovery.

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

### 5. Verify the binding before and after the first unattended boot

<!-- test:verify-clevis -->
```bash
clevis luks list -d /dev/disk/by-partlabel/disk-os-luks
```

## ZFS pool and keyfile setup

### 1. Create keyfile

Use the same passphrase on both hosts in a primary/standby pair (`echoes` and `dogs`, or `echoes-local` and `dogs-local`) so encrypted ZFS replication works.

<!-- test:create-keyfile -->
```bash
(
  set -eC
  umask 077
  systemd-ask-password "ZFS tank passphrase" > /root/tank_keyfile
)
```

### 2. Create or import `tank`

#### New pool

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

#### Existing pool

```bash
zpool import -f tank
zfs load-key tank
zfs mount -a
```

### 3. Reboot and verify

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
