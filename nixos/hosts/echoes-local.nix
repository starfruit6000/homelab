{
  imports = [
    (import ../profiles/local-vm.nix {
      cluster = "meddle-local";
      sshPort = 2223;
      apiPort = 26443;
    })
  ];

  networking.hostName = "echoes-local";
  networking.hostId = "e7fe6144";

  homelab.osDisk = "/dev/vda";

  services.rke2.extraFlags = [
    "--tls-san=echoes-local"
  ];
}
