{ hostPkgs, lib, ... }:
{
  name = "zfs-pool-setup";
  globalTimeout = 900;

  nodes = {
    localVm = {
      imports = [
        ../configuration.nix
        ../hosts/dogs-local.nix
        ../modules/vm-tank.nix
      ];
      virtualisation = {
        memorySize = 4096;
        cores = 2;
      };
    };

    bareMetal = {
      imports = [
        ../configuration.nix
        ../hosts/dogs.nix
      ];
      homelab.dac.enable = lib.mkForce false;
      virtualisation = {
        memorySize = 4096;
        cores = 2;
        qemu.drives = lib.mkAfter (
          map
            (index: {
              name = "tank-${toString index}";
              file = ''"''${NIX_TANK_DIR}/disk-${toString index}.qcow2"'';
              driveExtraOpts.format = "qcow2";
              deviceExtraOpts.serial = "tank-disk-${toString index}";
            })
            [
              1
              2
              3
              4
            ]
        );
      };
    };
  };

  testScript = ''
    import os
    import re
    import subprocess
    from pathlib import Path
    from tempfile import TemporaryDirectory

    # Extract explicitly tagged bash blocks from the runbook.
    runbook = Path("${../../docs/runbooks/installation.md}").read_text()
    blocks = dict(
        re.findall(
            r"^<!-- test:([a-z0-9-]+) -->\n```bash\n(.*?)^```",
            runbook,
            re.M | re.S,
        )
    )
    inspect_disks = blocks["inspect-disks"]
    create_keyfile = blocks["create-keyfile"]
    create_pool = blocks["create-pool"]
    verify = blocks["verify-pool"]

    def create_disk(path: str, size: str) -> None:
        subprocess.run(
            ["${hostPkgs.qemu-utils}/bin/qemu-img", "create", "-f", "qcow2", path, size],
            check=True,
        )

    def exercise_host(machine, tank_vdev: str, expected_pool_pattern: str) -> None:
        machine.start()
        machine.wait_for_unit("sshd.service")
        machine.succeed(inspect_disks)
        machine.wait_until_succeeds("systemctl is-failed zfs-import-tank.service")
        machine.fail("systemctl is-active rke2-server.service")
        machine.succeed("test ! -e /root/tank_keyfile")

        # Feed systemd-ask-password a guest-only, ephemeral credential.
        machine.succeed(
            "export CREDENTIALS_DIRECTORY=$(mktemp -d /run/ask.XXXXXX)\n"
            "trap 'rm -rf \"$CREDENTIALS_DIRECTORY\"' EXIT\n"
            "systemd-id128 new > \"$CREDENTIALS_DIRECTORY/password\"\n"
            + create_keyfile
        )
        machine.succeed("test $(stat -c %a /root/tank_keyfile) = 600")
        machine.succeed(f"TANK_VDEV=({tank_vdev})\n" + create_pool)
        machine.succeed("echo persisted > /tank/v3/probe")
        machine.shutdown()

        machine.start()
        machine.wait_for_unit("zfs-mount.service")
        status_output = machine.succeed(verify)
        assert expected_pool_pattern in status_output, (
            f"Expected {expected_pool_pattern!r} in verification output:\n{status_output}"
        )
        machine.succeed(
            "test $(zfs get -H -o value encryption tank/v3) = aes-256-gcm",
            "test $(zfs get -H -o value encryptionroot tank/v3) = tank",
            "test $(zfs get -H -o value keystatus tank/v3) = available",
            "test $(cat /tank/v3/probe) = persisted",
        )
        # The sandbox can start RKE2 but cannot pull Kubernetes images.
        machine.wait_until_succeeds("test $(systemctl show -p MainPID --value rke2-server) -gt 0")
        machine.shutdown()

    with TemporaryDirectory() as disks:
        os.environ["NIX_DISK_IMAGE"] = f"{disks}/local-vm-root.qcow2"
        os.environ["NIX_TANK_IMAGE"] = f"{disks}/local-vm-tank.qcow2"
        create_disk(os.environ["NIX_TANK_IMAGE"], "64G")
        exercise_host(
            localVm,
            "/dev/disk/by-id/virtio-tank-$(hostname)",
            "virtio-tank-dogs-local",
        )

    with TemporaryDirectory() as disks:
        os.environ["NIX_DISK_IMAGE"] = f"{disks}/bare-metal-root.qcow2"
        os.environ["NIX_TANK_DIR"] = disks
        for index in range(1, 5):
            create_disk(f"{disks}/disk-{index}.qcow2", "2G")
        exercise_host(
            bareMetal,
            "raidz2 /dev/disk/by-id/virtio-tank-disk-1 /dev/disk/by-id/virtio-tank-disk-2 /dev/disk/by-id/virtio-tank-disk-3 /dev/disk/by-id/virtio-tank-disk-4",
            "raidz2-0",
        )
  '';
}
