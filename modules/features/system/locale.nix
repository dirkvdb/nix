{
  flake.modules.nixos.locale =
    { ... }:
    {
      i18n = {
        defaultLocale = "en_US.UTF-8";
        supportedLocales = [
          "en_US.UTF-8/UTF-8"
          "nl_BE.UTF-8/UTF-8"
          "nl_NL.UTF-8/UTF-8"
        ];
        extraLocaleSettings = {
          LC_ADDRESS = "nl_BE.UTF-8";
          LC_IDENTIFICATION = "nl_BE.UTF-8";
          LC_MEASUREMENT = "nl_BE.UTF-8";
          LC_MONETARY = "nl_BE.UTF-8";
          LC_NAME = "nl_BE.UTF-8";
          LC_NUMERIC = "nl_BE.UTF-8";
          LC_PAPER = "nl_BE.UTF-8";
          LC_TELEPHONE = "nl_BE.UTF-8";
          LC_TIME = "nl_BE.UTF-8";
        };
      };
    };
}
