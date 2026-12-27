{
  cluster,
  sshPort,
  apiPort,
}:
let
  forward = hostPort: guestPort: {
    from = "host";
    host.address = "127.0.0.1";
    host.port = hostPort;
    guest.port = guestPort;
  };
in
{
  homelab.cluster = cluster;

  # Match the direct-kernel QEMU launcher's default ext4 root.
  boot.loader.grub.enable = false;
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  virtualisation.vmVariant = {
    imports = [ ../modules/vm-tank.nix ];

    services.rke2.extraFlags = [
      "--tls-san=${cluster}"
      "--tls-san=127.0.0.1"
    ];

    virtualisation = {
      graphics = false;
      cores = 4;
      memorySize = 8192;
      diskSize = 65536;
      forwardPorts = [
        (forward sshPort 22)
        (forward apiPort 6443)
      ];
    };
  };
}
