{
  imports = [
    ../modules/dac.nix
    ../modules/zfs.nix
  ];

  services.smartd = {
    enable = true;
    autodetect = true;
    defaults.autodetected = "-a -s (S/../.././02|L/../../6/03)";
  };
}
