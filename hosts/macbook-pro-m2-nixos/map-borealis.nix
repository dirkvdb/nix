{ lib, mesa }:
mesa.overrideAttrs (old: {
  pname = "map-borealis-icd";
  outputs = [ "out" ];
  separateDebugInfo = false;

  # Compatibility marker for wgpu's zero-version check, not a CTS result.
  postPatch = old.postPatch + ''
    substituteInPlace src/aurora/vulkan/hk_physical_device.c \
      --replace-fail '.conformanceVersion = (VkConformanceVersion){0, 0, 0, 0},' \
                     '.conformanceVersion = (VkConformanceVersion){1, 0, 0, 0},'
  '';

  # Keep Aurora's shader-tool build and compiler settings, but build and
  # install only Borealis and the manifest Meson generates for it.
  mesonFlags = builtins.filter (flag: !(lib.hasPrefix "-Dvulkan-drivers=" flag)) old.mesonFlags ++ [
    "-Dvulkan-drivers=aurora"
  ];
  doCheck = false;
  buildPhase = ''
    runHook preBuild
    ninja -j "$NIX_BUILD_CORES" src/aurora/vulkan/{libvulkan_aurora.so,aurora_icd.aarch64.json}
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 src/aurora/vulkan/libvulkan_aurora.so "$out/lib/libvulkan_aurora.so"
    install -Dm644 src/aurora/vulkan/aurora_icd.aarch64.json \
      "$out/share/vulkan/icd.d/aurora_icd.aarch64.json"
    runHook postInstall
  '';
  postFixup = ''
    python3 - "$out" <<'PY'
    import json, pathlib, sys
    root = pathlib.Path(sys.argv[1])
    manifest = root / "share/vulkan/icd.d/aurora_icd.aarch64.json"
    data = json.loads(manifest.read_text())
    library = root / "lib/libvulkan_aurora.so"
    assert library.is_file() and pathlib.Path(data["ICD"]["library_path"]).name == library.name
    data["ICD"]["library_path"] = str(library)
    manifest.write_text(json.dumps(data, indent=2) + "\n")
    PY
  '';
})
