{ pkgs, ... }:
{
  # Enrollment is manual. Clevis reads the Tang binding from the LUKS2 header.
  boot.initrd = {
    clevisLuksAskpass = {
      enable = true;
      useTang = true;
    };
    network.enable = true;
    network.flushBeforeStage2 = true;
  };

  environment.systemPackages = [ pkgs.clevis ];
}
