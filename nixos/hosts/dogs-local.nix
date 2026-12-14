{
  imports = [ ../profiles/libvirt-guest.nix ];

  networking.hostName = "dogs-local";
  services.rke2.extraFlags = [
    "--tls-san=animals-local"
    "--tls-san=dogs-local"
  ];
}
