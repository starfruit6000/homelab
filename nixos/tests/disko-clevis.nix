{ disko, nixpkgs }:
{
  hostPkgs,
  lib,
  pkgs,
  ...
}:
let
  tangIp = "192.168.1.2";
  tangPort = 7500;
  tangUrl = "http://${tangIp}:${toString tangPort}";
  targetIp = "192.168.1.3";

  evalDiskoRoot =
    osDisk:
    let
      eval = nixpkgs.lib.nixosSystem {
        system = pkgs.stdenv.hostPlatform.system;
        modules = [
          disko.nixosModules.disko
          ../modules/disko-root.nix
          {
            homelab.osDisk = osDisk;
            system.stateVersion = "26.11";
          }
        ];
      };
    in
    {
      failedAssertions = map (a: a.message) (lib.filter (a: !a.assertion) eval.config.assertions);
      warnings = eval.config.warnings;
    };

  assertionCases = pkgs.writeText "disko-root-assertions.json" (
    builtins.toJSON {
      wwn = evalDiskoRoot "/dev/disk/by-id/wwn-0x5000c500deadbeef";
      sda = evalDiskoRoot "/dev/sda";
      rawNvme = evalDiskoRoot "/dev/nvme0n1";
      validById = evalDiskoRoot "/dev/disk/by-id/nvme-Samsung_SSD_980_PRO_1TB_S5GXNF0R123456";
      validVirtio = evalDiskoRoot "/dev/vda";
      placeholder = evalDiskoRoot "/dev/disk/by-id/ata-REPLACE_WITH_DOGS_OS_DISK_ID";
    }
  );

  installedTopLevel =
    (nixpkgs.lib.nixosSystem {
      system = pkgs.stdenv.hostPlatform.system;
      modules = [
        disko.nixosModules.disko
        ../modules/disko-root.nix
        ../modules/clevis.nix
        (
          { modulesPath, ... }:
          {
            imports = [
              (modulesPath + "/testing/test-instrumentation.nix")
              (modulesPath + "/profiles/qemu-guest.nix")
            ];

            system.stateVersion = "26.11";
            networking.hostName = "target";
            networking.useDHCP = false;
            networking.interfaces.eth1.ipv4.addresses = [
              {
                address = targetIp;
                prefixLength = 24;
              }
            ];

            homelab.osDisk = "/dev/vda";
            homelab.clevis = {
              enable = true;
              inherit tangUrl;
            };

            boot.loader = {
              efi.canTouchEfiVariables = false;
              systemd-boot.graceful = true;
            };

            boot.kernelParams = [
              "ip=${targetIp}:::255.255.255.0::eth1:none"
            ];

            boot.initrd.kernelModules = [
              "virtiofs"
            ];

            fileSystems."/nix/store" = lib.mkForce {
              device = "nix-store";
              fsType = "virtiofs";
              neededForBoot = true;
              options = [ "ro" ];
            };

            environment.systemPackages = [ pkgs.cryptsetup ];

            documentation.enable = false;
            hardware.enableAllFirmware = lib.mkForce false;
          }
        )
      ];
    }).config.system.build.toplevel;

  installedClosureInfo = pkgs.closureInfo {
    rootPaths = [ installedTopLevel ];
  };

  commonDiskConfig = {
    virtualisation = {
      cores = 2;
      memorySize = 2048;
      diskSize = 4096;
      diskImage = "./target.qcow2";
      qemu.drives = lib.mkAfter [
        {
          name = "tank-decoy";
          file = ''"$NIX_DECOY_IMAGE"'';
          driveExtraOpts.format = "qcow2";
          deviceExtraOpts.serial = "tank-decoy";
        }
      ];
    };
  };
in
{
  name = "disko-clevis";
  globalTimeout = 900;

  nodes = {
    installer = {
      imports = [
        disko.nixosModules.disko
        ../modules/disko-root.nix
        ../modules/clevis.nix
        commonDiskConfig
      ];

      homelab.osDisk = "/dev/vda";
      homelab.clevis = {
        enable = true;
        inherit tangUrl;
      };

      # Generate disko scripts without overriding the live installer's own rootfs.
      disko.enableConfig = false;

      nix.enable = true;
      nix.settings = {
        substituters = lib.mkForce [ ];
        hashed-mirrors = null;
        connect-timeout = 1;
      };

      boot.supportedFilesystems = [ "vfat" ];
      documentation.enable = false;
      hardware.enableAllFirmware = lib.mkForce false;

      environment.systemPackages = with pkgs; [
        cryptsetup
        curl
        gptfdisk
        nixos-install-tools
        util-linux
      ];

      # Boot the installer from a separate /dev/vdb image so /dev/vda stays an
      # empty raw disk matching target's /dev/vda.
      virtualisation = {
        useDefaultFilesystems = false;
        emptyDiskImages = [ 1024 ];
        fileSystems."/" = {
          device = "/dev/vdb";
          fsType = "ext4";
          autoFormat = true;
        };
      };
    };

    tang = {
      virtualisation = {
        cores = 2;
        memorySize = 1024;
      };
      services.tang = {
        enable = true;
        listenStream = [ (toString tangPort) ];
        ipAddressAllow = [ "192.168.1.0/24" ];
      };
      networking.firewall.allowedTCPPorts = [ tangPort ];
      environment.systemPackages = [ pkgs.curl ];
    };

    target = {
      imports = [ commonDiskConfig ];
      virtualisation = {
        useBootLoader = true;
        useEFIBoot = true;
        useDefaultFilesystems = false;
        efi.keepVariables = false;
        mountHostNixStore = true;
        fileSystems."/" = {
          device = "/dev/disk/by-label/unused";
          fsType = "ext4";
        };
      };
    };
  };

  testScript =
    { nodes, ... }:
    ''
      import json
      import os
      import subprocess
      from pathlib import Path
      from tempfile import TemporaryDirectory

      with subtest("Verify disko-root safety assertions and placeholder warnings"):
          cases = json.loads(Path("${assertionCases}").read_text())

          assert any(
              "ZFS tank WWN drive" in msg for msg in cases["wwn"]["failedAssertions"]
          ), f"Expected WWN assertion failure, got: {cases['wwn']}"

          assert any(
              "unstable /dev/sd*" in msg for msg in cases["sda"]["failedAssertions"]
          ), f"Expected /dev/sd* assertion failure, got: {cases['sda']}"

          assert any(
              "/dev/disk/by-id/..." in msg for msg in cases["rawNvme"]["failedAssertions"]
          ), f"Expected raw /dev/nvme0n1 assertion failure, got: {cases['rawNvme']}"

          assert cases["validById"]["failedAssertions"] == [], cases["validById"]
          assert cases["validById"]["warnings"] == [], cases["validById"]

          assert cases["validVirtio"]["failedAssertions"] == [], cases["validVirtio"]
          assert cases["validVirtio"]["warnings"] == [], cases["validVirtio"]

          assert cases["placeholder"]["failedAssertions"] == [], cases["placeholder"]
          assert any(
              "REPLACE_WITH_" in msg for msg in cases["placeholder"]["warnings"]
          ), f"Expected placeholder warning, got: {cases['placeholder']}"

      with TemporaryDirectory() as tmpdir:
          decoy_image = f"{tmpdir}/tank-decoy.qcow2"
          subprocess.run(
              ["${hostPkgs.qemu-utils}/bin/qemu-img", "create", "-f", "qcow2", decoy_image, "64M"],
              check=True,
          )
          os.environ["NIX_DECOY_IMAGE"] = decoy_image

          with subtest("Start Tang server and verify advertisement"):
              tang.start()
              installer.start()
              tang.wait_for_unit("tangd.socket")
              tang.wait_for_unit("network.target")
              tang.wait_until_succeeds("curl -sf ${tangUrl}/adv")

          with subtest("Run disko layout and verify GPT, ESP, LUKS2, ext4, and decoy safety"):
              installer.wait_for_unit("multi-user.target")
              installer.wait_for_unit("network.target")
              installer.succeed("udevadm settle")

              # Write sentinel bytes to the decoy ZFS drive to verify disko leaves it untouched.
              installer.succeed(
                  "printf 'ZFS_TANK_DECOY_UNTOUCHED' | dd of=/dev/disk/by-id/virtio-tank-decoy bs=24 count=1 conv=fsync"
              )

              installer.succeed("IN_DISKO_TEST=1 ${lib.getExe nodes.installer.system.build.format}")
              installer.succeed("IN_DISKO_TEST=1 ${lib.getExe nodes.installer.system.build.mount}")

              gpt_info = installer.succeed("sgdisk -p /dev/vda")
              assert "EF00" in gpt_info and "disk-os-ESP" in gpt_info, gpt_info
              assert "disk-os-luks" in gpt_info, gpt_info

              installer.succeed("cryptsetup isLuks --type luks2 /dev/disk/by-partlabel/disk-os-luks")
              luks_status = installer.succeed("cryptsetup status root")
              assert "LUKS2" in luks_status and "discards" in luks_status, luks_status

              root_mnt = installer.succeed("findmnt -n -o SOURCE,FSTYPE /mnt").strip()
              assert root_mnt == "/dev/mapper/root ext4", root_mnt

              boot_mnt = installer.succeed("findmnt -n -o SOURCE,FSTYPE,OPTIONS /mnt/boot").strip()
              assert "vfat" in boot_mnt and "fmask=0077" in boot_mnt and "dmask=0077" in boot_mnt, boot_mnt

              decoy_head = installer.succeed(
                  "dd if=/dev/disk/by-id/virtio-tank-decoy bs=24 count=1 status=none"
              )
              assert decoy_head == "ZFS_TANK_DECOY_UNTOUCHED", repr(decoy_head)
              installer.fail("blkid /dev/disk/by-id/virtio-tank-decoy")

          with subtest("Bind LUKS2 root volume to Tang with Clevis"):
              installer.wait_until_succeeds("curl -sf ${tangUrl}/adv")
              installer.succeed(
                  """printf 'disko' | clevis luks bind -y -k - -d /dev/disk/by-partlabel/disk-os-luks tang '{"url":"${tangUrl}"}'"""
              )
              bound_list = installer.succeed(
                  "clevis luks list -d /dev/disk/by-partlabel/disk-os-luks"
              )
              assert "${tangUrl}" in bound_list, bound_list
              luks_dump = installer.succeed(
                  "cryptsetup luksDump /dev/disk/by-partlabel/disk-os-luks"
              )
              assert "clevis" in luks_dump, luks_dump

          with subtest("Install NixOS with systemd-boot onto the encrypted disko root"):
              installer.succeed("mkdir -p /mnt/nix/store /mnt/etc /mnt/nix/var/nix/profiles")
              installer.succeed("mount --bind /nix/store /mnt/nix/store")
              installer.succeed(
                  "nix-store --load-db < ${installedClosureInfo}/registration"
              )
              installer.succeed("touch /mnt/etc/NIXOS")
              installer.succeed(
                  "nix-env -p /mnt/nix/var/nix/profiles/system --set ${installedTopLevel}"
              )
              installer.succeed(
                  "NIXOS_INSTALL_BOOTLOADER=1 nixos-enter --root /mnt -- ${installedTopLevel}/bin/switch-to-configuration boot"
              )
              installer.succeed("test -f /mnt/boot/loader/loader.conf")
              installer.succeed("test -f /mnt/boot/EFI/systemd/systemd-bootx64.efi")
              installer.succeed("test -f /mnt/boot/EFI/BOOT/BOOTX64.EFI")
              installer.succeed("umount -R /mnt")
              installer.succeed("cryptsetup close root")
              installer.succeed("sync")
              installer.shutdown()

          # Boot the installed system on the same disk image via UEFI + systemd-boot.
          target.state_dir = installer.state_dir

          with subtest("Boot guest unattended via Tang initrd LUKS unlock"):
              tang_accepts_before = int(
                  tang.succeed("systemctl show -p NAccepted --value tangd.socket").strip()
              )
              target.start()
              target.wait_for_unit("multi-user.target")

              tang_accepts_after_boot1 = int(
                  tang.succeed("systemctl show -p NAccepted --value tangd.socket").strip()
              )
              assert tang_accepts_after_boot1 > tang_accepts_before, (
                  f"Expected Tang socket accepts to increment during initrd unlock: "
                  f"before={tang_accepts_before}, after={tang_accepts_after_boot1}"
              )

              root_mnt = target.succeed("findmnt -n -o SOURCE,FSTYPE /").strip()
              assert root_mnt == "/dev/mapper/root ext4", root_mnt

              boot_mnt = target.succeed("findmnt -n -o SOURCE,FSTYPE,OPTIONS /boot").strip()
              assert "vfat" in boot_mnt and "fmask=0077" in boot_mnt and "dmask=0077" in boot_mnt, boot_mnt

              luks_status = target.succeed("cryptsetup status root")
              assert "LUKS2" in luks_status and "discards" in luks_status, luks_status

              target.succeed("test -f /boot/loader/loader.conf")
              target.succeed("test -f /boot/EFI/systemd/systemd-bootx64.efi")
              target.succeed("command -v clevis")

              bound_list = target.succeed(
                  "clevis luks list -d /dev/disk/by-partlabel/disk-os-luks"
              )
              assert "${tangUrl}" in bound_list, bound_list

              decoy_head = target.succeed(
                  "dd if=/dev/disk/by-id/virtio-tank-decoy bs=24 count=1 status=none"
              )
              assert decoy_head == "ZFS_TANK_DECOY_UNTOUCHED", repr(decoy_head)

              target.succeed("echo unlocked-via-tang > /var/lib/disko-clevis-probe")
              target.succeed("sync")
              target.shutdown()

          with subtest("Reboot guest and verify repeated unattended Tang unlock and persistence"):
              target.start()
              target.wait_for_unit("multi-user.target")

              tang_accepts_after_boot2 = int(
                  tang.succeed("systemctl show -p NAccepted --value tangd.socket").strip()
              )
              assert tang_accepts_after_boot2 > tang_accepts_after_boot1, (
                  f"Expected Tang socket accepts to increment on reboot: "
                  f"boot1={tang_accepts_after_boot1}, boot2={tang_accepts_after_boot2}"
              )

              probe = target.succeed("cat /var/lib/disko-clevis-probe").strip()
              assert probe == "unlocked-via-tang", repr(probe)

              target.shutdown()
              tang.shutdown()
    '';
}
