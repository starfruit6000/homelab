{
  imports = [
    (import ../profiles/local-vm.nix {
      cluster = "animals-local";
      sshPort = 2222;
      apiPort = 16443;
    })
  ];

  networking.hostName = "dogs-local";
  networking.hostId = "6b55b852";

  homelab.osDisk = "/dev/vda";

  services.rke2.extraFlags = [
    "--tls-san=dogs-local"
  ];
}
