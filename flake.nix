{
  description = "nix system flake";

  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";

    # prebuilt database for nix-index (find packages for missing binaries)
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    xilo = {
      url = "github:stubbedev/xilo/v2.0.10";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    ram = {
      url = "github:dirkvdb/ram";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    map = {
      url = "github:dirkvdb/map";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tabulite = {
      url = "github:dirkvdb/tabulite";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    topq = {
      url = "github:dirkvdb/topq";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ai-usagebar = {
      url = "github:akitaonrails/ai-usagebar/v1.64.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    obsidian-extensions = {
      url = "github:karaolidis/nix-obsidian-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.home-manager.follows = "home-manager";
    };

    # Keep Aurora's own nixpkgs pin for its prebuilt hardware packages.
    aurora.url = "github:aurora-silicon/nixos-aurora/channel-testing";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvf = {
      url = "github:NotAShelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixflix.url = "github:kiriwalawren/nixflix/v7.2.0";

    vpn-jumphost = {
      url = "github:VITO-RMA/vpn-jumphost";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-amd-ai = {
      url = "github:noamsto/nix-amd-ai";
      # inputs.nixpkgs.follows = "nixpkgs";
    };

    silent-sddm = {
      url = "github:uiriansan/SilentSDDM";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent.url = "github:NousResearch/hermes-agent/v1.1.2";

    skwir = {
      url = "github:skwir-org/skwir/v0.11.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    flea = {
      url = "github:thisisgm/flea/v0.6.1";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.flake-parts.flakeModules.modules
        (inputs.import-tree ./modules/features)
        (inputs.import-tree.match ".*/default.nix" ./modules/quadlets)
        (inputs.import-tree.match ".*/host.nix" ./hosts)
        ./modules/systems
      ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    };
}
