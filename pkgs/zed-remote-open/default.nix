{
  lib,
  stdenv,
  writeTextFile,
  fish,
  coreutils,
  gnugrep,
  socat,
  systemd,
}:
let
  runtimePath = lib.makeBinPath (
    [
      coreutils
      gnugrep
      socat
    ]
    ++ lib.optional stdenv.hostPlatform.isLinux systemd
  );
in
writeTextFile {
  name = "zed-remote-open";
  executable = true;
  destination = "/bin/zed-remote-open";
  text = ''
    #!${lib.getExe fish} --no-config
    set -gx PATH ${runtimePath} $PATH
  ''
  + builtins.readFile ./zed-remote-open.fish;
  checkPhase = ''
    ${lib.getExe fish} --no-execute "$target"
  '';
  meta = {
    description = "Open a path on an SSH server in the workstation's Zed via a reverse-forwarded Unix socket";
    mainProgram = "zed-remote-open";
    platforms = lib.platforms.unix;
  };
}
