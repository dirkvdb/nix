{
  flake.modules.nixos.certificates =
    { ... }:

    {
      security.pki.certificateFiles = [
        ./mosquitto-ca.crt
      ];
    };
}
