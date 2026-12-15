{
  imports = [
    (import ../profiles/local-vm.nix {
      sshPort = 2222;
      apiPort = 16443;
    })
  ];

  networking.hostName = "dogs-local";
  networking.hostId = "6b55b852";

  services.rke2.extraFlags = [
    "--tls-san=animals-local"
    "--tls-san=dogs-local"
  ];
}
