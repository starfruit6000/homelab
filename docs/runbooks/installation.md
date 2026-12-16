# Installation

Run as `root` on the target host.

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
