# System detection

os_cmd := if os() == "macos" { "darwin" } else { "os" }
hostname := `hostname`
system_config := if hostname == "p260182" { "dell-workstation" } else { hostname }

# Default recipe - show available commands
default:
    @just --list

# ===== NixOS/Darwin Build Commands =====

# Build the system configuration
build:
    nh {{ os_cmd }} build . -H {{ system_config }}

# Build the native ARM MacBook system and publish it to the ARM cache (no activation)
build-arm-cache:
    nix build .#nixosConfigurations.macbook-pro.config.system.build.toplevel --no-update-lock-file --max-jobs 1 --cores 12 --out-link result-arm --print-build-logs
    just push-arm-cache ./result-arm

deploy-mediastation:
    nh os switch . \
        --hostname mediastation \
        --build-host mini \
        --target-host mediastation

# Build all selected aarch64 user-space apps on x86_64, without QEMU
# Allow cached ARM wrappers to substitute even when upstream disables substitution.
build-aarch64-apps cores="12":
    nix build .#aarch64-apps --no-update-lock-file --max-jobs 1 --cores {{ cores }} --option extra-platforms "" --option always-allow-substitutes true --builders "" --out-link result-aarch64-apps --print-build-logs

# Build one app (e.g. topq, omasend or tabulite) without rebuilding the bundle
build-aarch64-app package cores="18":
    nix build ".#{{ package }}-aarch64" --no-update-lock-file --max-jobs 1 --cores {{ cores }} --option extra-platforms "" --option always-allow-substitutes true --builders "" --out-link "result-{{ package }}-arm" --print-build-logs

# Build and upload all aarch64 apps using the dedicated ARM cache token
publish-aarch64-apps cores="18":
    nixcfg-publish-aarch64-apps "{{ cores }}"

# Cross-compile pinned Zed on x86_64; refuse any ARM builds under QEMU
build-zed-arm cores="12":
    nix build .#zed-editor-aarch64 --no-update-lock-file --max-jobs 1 --cores {{ cores }} --option extra-platforms "" --builders "" --out-link result-zed-arm --print-build-logs

# Publish the cross-built Zed closure to the cache used by the ARM MacBook
publish-zed-arm cores="12": (build-zed-arm cores)
    just push-arm-cache ./result-zed-arm

# Upload an existing ARM build using its dedicated SOPS token
push-arm-cache path:
    @test -r /run/secrets/xilo_aarch64_push_token && test -s /run/secrets/xilo_aarch64_push_token || { echo "ARM cache token is missing or unreadable: deploy xilo_aarch64_push_token first." >&2; exit 1; }
    @XILO_TOKEN="$(cat /run/secrets/xilo_aarch64_push_token)" xilo push admin/aarch64 "{{ path }}"

bumpzed version:
    nix shell nixpkgs#python3 -c python3 ./scripts/bump-zed.py "{{ version }}"

bumppkg package version:
    nix shell nixpkgs#python3 -c python3 ./scripts/bump-pkg.py "{{ package }}" "{{ version }}"

# Apply the color palette of one image onto another (uses uv to fetch pillow/numpy)
color-transfer source target output *args:
    nix shell nixpkgs#uv -c uv run ./scripts/color-transfer.py "{{ source }}" "{{ target }}" "{{ output }}" {{ args }}

# Test the system configuration
test:
    nh {{ os_cmd }} test . -H {{ system_config }}
    nixcfg-reload

# Switch to the new system configuration
switch:
    nh {{ os_cmd }} switch . -H {{ system_config }}

# Set configuration to activate on next boot
switch_on_boot:
    nh {{ os_cmd }} boot . -H {{ system_config }}

# Update flake inputs
update:
    nix flake update

# Check all configurations
check:
    nix flake show
    nix eval --raw .#nixosConfigurations.mini.config.system.build.toplevel.type
    nix eval --raw .#nixosConfigurations.macbook-pro.config.system.build.toplevel.type
    nix eval --raw .#nixosConfigurations.wsl.config.system.build.toplevel.type
    nix eval --raw .#nixosConfigurations.mediastation.config.system.build.toplevel.type
    nix eval --raw .#nixosConfigurations.macmini.config.system.build.toplevel.type
    nix eval --raw .#nixosConfigurations.dell-workstation.config.system.build.toplevel.type
    nix eval --raw .#nixosConfigurations.installer.config.system.build.toplevel.type
    nix eval --raw .#darwinConfigurations.macbook-pro-osx.system.type
    nix eval --raw .#homeConfigurations.hpc.activationPackage.type

# Build a bootable installer ISO with all configs baked in
# Cleanup task available in just 1.54
# [continue]
# iso: && _iso-cleanup
iso:
    @nix shell nixpkgs#openssl -c bash -c 'read -rsp "Encryption password: " PASS; echo; read -rsp "Confirm password: " PASS2; echo; [ "$PASS" = "$PASS2" ] || { echo "Passwords do not match."; exit 1; }; echo "Encrypting files for inclusion in ISO..."; openssl enc -aes-256-cbc -salt -pbkdf2 -pass "pass:$PASS" -in ~/.local/share/desktop.key -out hosts/installer/desktop.key.enc; openssl enc -aes-256-cbc -salt -pbkdf2 -pass "pass:$PASS" -in ~/.config/sops/age/keys.txt -out hosts/installer/age-keys.txt.enc; echo "  Encrypted desktop.key and age-keys.txt"'
    git add -f hosts/installer/desktop.key.enc hosts/installer/age-keys.txt.enc
    nix build .#nixosConfigurations.installer.config.system.build.isoImage -L
    git rm -f --cached hosts/installer/desktop.key.enc 2>/dev/null
    git rm -f --cached hosts/installer/age-keys.txt.enc 2>/dev/null
    rm -f hosts/installer/desktop.key.enc hosts/installer/age-keys.txt.enc
    @echo "ISO built:"
    @ls -lh result/iso/*.iso

# _iso-cleanup:
# -git rm -f --cached hosts/installer/desktop.key.enc 2>/dev/null
# rm -f hosts/installer/desktop.key.enc

# Build the installer ISO and burn it to a USB drive
burniso: iso
    nix run nixpkgs#caligula -- burn -z none -s skip result/iso/nixos-*.iso

secrets_edit:
    sops modules/features/system/sops/secrets.yaml

# ===== Docker Testing for HPC Home-Manager Config =====

# Test HPC home-manager config in Docker (builds image if needed and launches shell)
docker-hpc-test:
    @bash -euo pipefail -c ' \
        docker_cmd=(docker); \
        if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then \
          docker_cmd=(docker); \
        elif command -v docker >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1 && sudo -n docker info >/dev/null 2>&1; then \
          echo "Docker requires sudo; using sudo docker." >&2; \
          docker_cmd=(sudo docker); \
        elif command -v docker >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1 && [ -t 0 ] && sudo docker info >/dev/null 2>&1; then \
          echo "Docker requires sudo; using sudo docker." >&2; \
          docker_cmd=(sudo docker); \
        elif command -v podman >/dev/null 2>&1 && podman info >/dev/null 2>&1; then \
          echo "Docker unavailable; using podman." >&2; \
          docker_cmd=(podman); \
        else \
          echo "Container runtime not reachable (docker/podman)." >&2; \
          echo "If you have Docker installed: start it and ensure your user can access /var/run/docker.sock." >&2; \
          exit 1; \
        fi; \
        if ! "${docker_cmd[@]}" image inspect nix-hpc-test >/dev/null 2>&1; then \
          echo "Building Docker image..."; \
          "${docker_cmd[@]}" build -t nix-hpc-test -f hosts/hpc/hpctest.Dockerfile .; \
        fi; \
        run_flags="-i"; \
        if [ -t 0 ] && [ -t 1 ]; then run_flags="-it"; fi; \
        exec "${docker_cmd[@]}" run ${run_flags} --rm --name nix-hpc-test-container nix-hpc-test \
      '

# Clean up Docker test image and containers
docker-hpc-clean:
    @bash -euo pipefail -c ' \
        docker_cmd=(docker); \
        if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then \
          docker_cmd=(docker); \
        elif command -v docker >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1 && sudo -n docker info >/dev/null 2>&1; then \
          docker_cmd=(sudo docker); \
        elif command -v docker >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1 && [ -t 0 ] && sudo docker info >/dev/null 2>&1; then \
          docker_cmd=(sudo docker); \
        elif command -v podman >/dev/null 2>&1 && podman info >/dev/null 2>&1; then \
          docker_cmd=(podman); \
        else \
          echo "No container runtime reachable (docker/podman); nothing to clean." >&2; \
          exit 0; \
        fi; \
        "${docker_cmd[@]}" rm -f nix-hpc-test-container 2>/dev/null || true; \
        "${docker_cmd[@]}" rmi nix-hpc-test 2>/dev/null || true; \
        echo "Docker HPC test environment cleaned up" \
      '
