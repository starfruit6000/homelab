{ config, lib, ... }:
let
  cfg = config.homelab.dac;
in
{
  options.homelab.dac = {
    enable = lib.mkEnableOption "Direct-Attach Copper (DAC) IPv6 point-to-point link";

    nic = lib.mkOption {
      type = lib.types.str;
      description = "Network interface name for the DAC link.";
    };

    ipv6 = lib.mkOption {
      type = lib.types.str;
      description = "Static IPv6 address for the local end of the DAC link.";
    };

    prefixLength = lib.mkOption {
      type = lib.types.ints.between 0 128;
      default = 64;
      description = "IPv6 prefix length for the DAC link.";
    };

    mtu = lib.mkOption {
      type = lib.types.ints.positive;
      default = 9000;
      description = "MTU for the DAC interface.";
    };

    peerIpv6 = lib.mkOption {
      type = lib.types.str;
      description = "IPv6 address of the remote peer over the DAC link.";
    };

    peerHostname = lib.mkOption {
      type = lib.types.str;
      description = "Hostname mapped to the peer IPv6 address in /etc/hosts.";
    };
  };

  config = lib.mkIf cfg.enable {
    # The point-to-point link cannot reach Tang.
    boot.initrd.systemd.network.wait-online.ignoredInterfaces = [ cfg.nic ];

    networking.interfaces.${cfg.nic} = {
      useDHCP = false;
      mtu = cfg.mtu;
      ipv6.addresses = [
        {
          address = cfg.ipv6;
          prefixLength = cfg.prefixLength;
        }
      ];
    };

    networking.hosts.${cfg.peerIpv6} = [ cfg.peerHostname ];
  };
}
