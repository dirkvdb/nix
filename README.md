# Manual steps after setting up NixOS
If secure boot is enabled
```bash
sudo sbctl create-keys
```

Register the KeePassXC Git credential helper:
- git-credential-keepassxc configure

## Unattended Tailscale enrollment for personal devices

The MacBook and Dell use untagged Tailscale enrollment so they can use Taildrop.
Generate an auth key from the Tailscale account that owns both devices. Leave
**Tags** and **Ephemeral** off, and enable **Reusable** to enroll both with one
key. Use a short expiry; enrollment persists after the auth key expires.

From the repo root, open `sops edit modules/features/system/sops/secrets.yaml` and set
`tailscale_personal_auth_key` to the new key. Leave `tailscale_client_secret`
unchanged; other hosts still use it for tagged enrollment.

A device that is already connected as `tag:nixos` won't be automatically
re-enrolled. After applying the configuration, migrate it once from a local
terminal (reauthentication can interrupt tailnet connectivity):

```bash
sudo tailscale login --advertise-tags= --auth-key=file:/run/secrets/tailscale_personal_auth_key
```

Run `tailscale file cp --targets` to check for eligible peers. Once both devices
are enrolled, you can revoke the reusable key without disconnecting them.

# Install home manager config on a non nixos system
```bash
nix run github:nix-community/home-manager/release-26.11 -- \
  switch --flake "$HOME/nix#hpc" -b backup
```

# aarch64 application cache

Build the MacBook's custom user-space applications without
QEMU or remote builders:

```bash
just publish-aarch64-apps
```

Build Flea alone with `just build-aarch64-app flea`. This cross-compiles Flea
using its upstream package definition; Home Manager configures its desktop
integrations.

## Remote cross-builds from the MacBook

The MacBook uses `mini.fritz.box` as an x86_64 remote builder for the existing
ARM cross-packages when their outputs are missing from the configured caches.
Native ARM packages still build locally. Runtime x86_64 emulation remains
enabled, but Nix does not schedule local builds through QEMU.

Deploy mini's configuration first, then the MacBook's configuration. The Nix
daemon authenticates using the MacBook's `/etc/ssh/ssh_host_ed25519_key`; mini
allows its public key through the Nix-only `nix-ssh` account. This account is a
trusted Nix user, so the MacBook must be trusted by mini. If the MacBook's host
key changes, update the authorized key in mini's configuration.

Use normal system builds (`just build`) on the MacBook. The
`build-aarch64-apps` and `build-aarch64-app` recipes are for direct builds on an
x86_64 machine and explicitly disable remote builders. Remote build results are
copied back to the MacBook, but are not automatically uploaded to Xilo. If mini
is unavailable, uncached x86_64 builds cannot complete until it is reachable.

## MacBook Apple Silicon support

`macbook-pro` uses Aurora's hardware-only module from `channel-testing`.
Aurora keeps its own Nixpkgs pin for the kernel, Mesa, and audio packages so
these can come from its signed binary cache.

### Stage 2 on the M2 MacBook Pro

The NixOS systemd-boot installer creates or replaces `/boot/m1n1/boot.bin`
from Aurora's checked Stage 2 build (aura, kernel device trees, and U-Boot).
No previous `boot.bin` is required. The build requires the `j414s` board and
checks that the device trees come from the configured kernel. To build just
the image and inspect `manifest.json` without installing it:

```sh
nix build .#nixosConfigurations.macbook-pro.config.system.build.auroraStage2 --out-link result-stage2
cat result-stage2/manifest.json
```

A fresh NixOS install still needs Apple Silicon Stage 1 provisioned for
`m1n1/boot.bin`, the Mac's `vendorfw/firmware.cpio` on the EFI partition,
and that partition mounted at `/boot` in the target system. This uses NixOS
`extraFiles`, not Aurora's trial boot or automatic recovery services. Keep a
known-working copy of `boot.bin` accessible from macOS before upgrading.
Stage 2 runs before the generation menu; reinstalling a generation that omits
this file can remove it.

For the first build, the running system may not know about Aurora's cache yet.
Pass the cache settings for that build without changing the running system:

```sh
NIX_CONFIG='extra-substituters = https://pkgs.aurorasilicon.org/nixos-aurora/cache
extra-trusted-public-keys = aurora-nixos-1:ZxmPNEWsrzgXai+W+dlTE8cachb1xaatfXKK8X8go14=' just build
```

### Touch ID for Noctalia

Noctalia uses Aurora's patched `fprintd` directly to unlock the MacBook.
An enrolled finger can unlock the screen after a restart without first entering
a password. Password unlock remains available. PAM fingerprint authentication
is disabled, and `sudo` can still use the SSH agent.

The first boot initializes persistent Secure Enclave state and extracts missing
calibration data from the Mac. Check readiness before enrolling:

```sh
systemctl status aurora-sep.service aurora-sep-ready.service
fprintd-list dirk
fprintd-enroll -f right-index-finger dirk
fprintd-verify -f right-index-finger dirk
```

Run the fingerprint commands as `dirk`, not root. Enrollment stores a print;
skip enrollment if the finger is already registered. See [Aurora's SEP documentation](https://github.com/aurora-silicon/nixos-aurora/blob/main/sep/README.md).

# Dendritic configuration

`flake.nix` uses `flake-parts` and `import-tree` to discover feature files in
`modules/features/`, Quadlet `default.nix` files and `hosts/*/host.nix`.
Git-add new files so Nix sees them. Discovery registers modules; it does not
activate them on every machine.

Keep related settings together, as in `modules/features/apps/ghostty.nix`.
A feature can publish multiple modules, for example:

```nix
{
  flake.modules.nixos.example = { pkgs, ... }: {
    environment.systemPackages = [ pkgs.jq ];
  };
  flake.modules.darwin.example = { pkgs, ... }: {
    environment.systemPackages = [ pkgs.jq ];
  };
}
```

Select `nixos.example` or `darwin.example` in a host's `features` list,
or include it in a reusable group in `modules/features/bundles.nix`.
Existing `local.*` switches still control optional settings within bundles.
`modules/systems/default.nix` supplies the host builders and external integrations.

Use `flake.modules.generic` for modules shared across classes, including
those that read system options and configure the user via `mkHome`.
Native Home Manager modules use `flake.modules.homeManager`: see `user/git.nix`,
imported by `user/home-manager/default.nix` and directly by `hosts/hpc/host.nix`.
The installer has its own module list.

Group features by domain (`apps`, `desktop`, `services`, `system`, `user`),
not by platform. Keep all app modules directly in `apps/<name>.nix` and
reserve `apps/<name>/` for data files. Other domains can use `<name>.nix`
or `<name>/default.nix` with adjacent assets.
Keep private Nix helpers in `_helpers/` and import
them explicitly: `import-tree` skips underscore-prefixed paths. Directory names
do not determine module names or host selection.

# Podman Quadlets

Reusable Quadlet modules live in `modules/quadlets/<name>/default.nix` and are
automatically discovered by `flake.nix`. Each is disabled by
default. Enable them in a host configuration:

```nix
quadlets = {
  homarr.enable = true;
  frigate.enable = true;
  home-assistant.enable = false;
};
```

To add a Quadlet, define `flake.modules.nixos.<name>` in `modules/quadlets/<name>/default.nix`, expose
`quadlets.<name>.enable`, and gate its configuration with `lib.mkIf`.
Include it in the `nixos.quadlets` bundle in `modules/features/bundles.nix`. Use `generate-units.nix` to register the
build-time generated service through `systemd.packages`, and declare its
`systemd.units."<service>.service".wantedBy`. This lets NixOS activation manage
changes, removal, and SOPS-triggered restarts rather than relying only on
runtime-generated units.

Enabled Quadlets contribute entries to Homepage's `Quadlets` group when
`services.homepage-dashboard.enable` is enabled. Each module owns its entry via
`services.homepage-dashboard.quadletEntries`; links use the configured hostname
and status checks use localhost. Disabling a Quadlet removes its entry, without
changing whether Homepage itself is enabled.

See the [Frigate module README](modules/quadlets/frigate/README.md) for
configuration, GPU acceleration, and migration instructions.

Home Assistant remains disabled on mediastation. Enabling it opens TCP port
`8123` and uses the original host-networked, privileged container definition.
Homarr retains its existing port `8083`, data directory, and encryption key.
Container images are downloaded on first service startup, not during the Nix
system build.
