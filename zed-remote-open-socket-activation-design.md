# Zed remote open — socket activation first

**Architecture and implementation plan | Revision 3 | 9 December 2026**

Status: proposed; supersedes revision 2 (Tailcat-first) for MVP implementation. Preserve revision 2 as a reference for an optional fallback. No implementation or target-machine testing has been completed.

## 1. Goal

Enable the following workflow from a regular SSH terminal:

```fish
ssh myserver
cd ~/projects/myproject
zed .
```

The command should open the project in the Zed GUI on the **local workstation**, with Zed establishing its own native SSH remote-development connection to the server. File access, language servers, tasks and builds remain remote. The original terminal session remains independent of Zed's session.

The solution should work on NixOS with Home Manager, use no HTTP endpoint or TCP listening port, and require no continuously running application daemon. It should also be suitable for shared Linux servers, subject to their SSH policy and the trust boundary described below.

## 2. Background and design decision

**Decision:** start with OpenSSH reverse Unix-domain socket forwarding and systemd user socket activation. Do not install or run Tailcat for the MVP. The existing SSH connection already provides an encrypted callback channel, and the systemd user manager already exists on the workstation. The only idle resource added is a listening Unix socket managed by systemd; the application handler runs for one request and exits.

Tailcat `serve exec` activates the request handler on demand, not the Tailcat transport itself. A conventional systemd socket cannot receive the first authenticated Tailcat/WireGuard request on behalf of an absent Tailcat process: that process maintains the peer/rendezvous state needed to make the connection reachable. No supported Tailcat socket-activation mechanism has been established. Do not confuse forwarding to a Unix socket with socket activation of Tailcat itself.

Use a deliberately staged feasibility spike before implementing any Rust code or reusable Home Manager module. If SSH forwarding is approved and the spike passes, stop evaluating Tailcat unless a concrete limitation emerges.

Zed already accepts remote paths from its local CLI:

```fish
zed ssh://myserver-zed/home/alice/projects/myproject
```

However, Zed's remote-development documentation identifies invoking `zed` from a remote terminal as a limitation. The missing piece is a way for a command on the server to notify the local workstation.

[KurtPreston/zed-remote-open](https://github.com/KurtPreston/zed-remote-open) is a useful reference: it sends a newline-terminated SSH URL over a reverse-forwarded TCP connection. The proposed implementation retains its small request/response model but changes the transport to Unix domain sockets and uses systemd socket activation on Linux.

| Aspect | Reference approach | Proposed approach |
| --- | --- | --- |
| Transport | Reverse-forwarded TCP | Reverse-forwarded Unix domain socket |
| Protocol | SSH URL and acknowledgement | Absolute path and acknowledgement |
| Local listener | Application listener | systemd user socket activation |
| Target selection | Supplied by request | Fixed by local listener configuration |
| Access control | Loopback reachability | Private directories and socket permissions |
| GUI | Local Zed | Local Zed |

This is intentionally a small independent implementation, not a wire-compatible drop-in replacement for the reference repository. Sending only a path lets the workstation control which SSH host is opened, rather than allowing a remote requester to supply an arbitrary destination.

## 3. Architecture

```mermaid
sequenceDiagram
    participant T as Local terminal
    participant S as Remote shell
    participant R as Remote Unix socket
    participant L as Local systemd user socket
    participant H as One-shot handler
    participant Z as Local Zed GUI
    T->>S: ssh myserver (reverse Unix socket forward)
    S->>R: zed . (send absolute project path)
    R->>L: Forward through existing SSH connection
    L->>H: Activate one service instance
    H->>H: Validate path and select configured SSH alias
    H->>Z: Launch local Zed CLI via transient user service
    H-->>S: OK or ERR (via reverse tunnel)
    Z->>S: Separate native SSH remote-development connection
```

There are two distinct SSH connections:

1. **Interactive connection:** originates at the workstation and exposes a private Unix socket on the remote server. Requests travel back through this existing encrypted SSH connection.
2. **Zed connection:** originates at the workstation when the local Zed CLI receives the remote path. It uses Zed's normal SSH implementation, without opening a second copy of the reverse socket.

Example socket layout (UIDs and names are illustrative):

| Location | Path |
| --- | --- |
| Workstation, UID 1000 | `/run/user/1000/zed-open/myserver.sock` |
| Server, UID 1001 | `/run/user/1001/zed-open/workstation.sock` |

Use a separate local socket for each configured SSH target and a separate remote socket for each workstation. The former binds a request to a configured target; the latter avoids collisions when connecting from different workstations.

## 4. SSH configuration

### 4.1 Prepare the remote socket directory

On the server, determine the actual runtime directory and create a private directory before establishing the forwarding session:

```fish
id -u
printf '%s\n' "$XDG_RUNTIME_DIR"
install -d -m 0700 /run/user/1001/zed-open
```

The example assumes the remote login creates `/run/user/1001` through PAM/systemd. Verify that this directory exists when the SSH forwarding request is processed. If it does not, use a securely provisioned, user-owned `0700` directory on a server-local filesystem instead. Do not assume a home directory on NFS supports Unix sockets. Do not use a predictable socket directly in a shared `/tmp` directory.

Provision the directory through a remote login without forwarding, or through server-side configuration. Runtime directories may disappear on logout or reboot; recreate them as needed. Keep socket paths short (Linux pathname sockets have a roughly 107-byte pathname limit).

### 4.2 Configure the workstation's SSH client

Use distinct SSH aliases for interactive sessions and Zed, while keeping their connection settings identical:

```sshconfig
Host myserver myserver-zed
    HostName server.example.org
    User alice
    ForwardAgent no

Host myserver
    RemoteForward /run/user/1001/zed-open/workstation.sock /run/user/1000/zed-open/myserver.sock
    ExitOnForwardFailure yes
    ControlMaster no
    ControlPath none

Host myserver-zed
    ControlMaster no
    ControlPath none
```

`RemoteForward` takes the **remote listening socket first** and the **local destination socket second**. Use explicit absolute paths for initial deployment; the remote UID may differ from the workstation UID. Do not expand a workstation environment variable expecting it to resolve on the server.

The dedicated Zed alias is important: otherwise, Zed may inherit the interactive alias's `RemoteForward` directive and attempt to bind the same remote socket. Ensure no wildcard SSH configuration introduces an additional forward on the Zed alias. Zed manages its own SSH connections and may override multiplexing options; verify the installed version's behaviour.

Inspect effective configuration:

```fish
ssh -G myserver | grep -E '^(hostname|user|remoteforward|controlpath) '
ssh -G myserver-zed | grep -E '^(hostname|user|remoteforward|controlpath) '
```

### 4.3 Server prerequisites

OpenSSH must allow remote StreamLocal forwarding. Check with the administrator on managed servers. Relevant `sshd_config` settings are:

```sshconfig
AllowStreamLocalForwarding remote
StreamLocalBindMask 0177
StreamLocalBindUnlink no
```

These are example policy settings, **not** a recommendation to change global server configuration. The default forwarding policy may already allow this. `DisableForwarding`, authorized-key restrictions and applicable `Match` rules can override the expected behaviour. Keep the existing policy unless a scoped change is explicitly approved. The server-side settings control the remote listening socket's creation permissions and unlink behaviour; setting them only in the workstation's `ssh_config` is not sufficient.

The MVP allows one forwarding connection per remote socket. Additional terminals can use the plain Zed alias or another alias without forwarding, but must explicitly use the already-established socket if they want the open command. A later enhancement can reuse an interactive SSH ControlMaster with a control path distinct from Zed's connections.

### 4.4 Socket lifecycle

- A remote socket can remain on disk after disconnection. A stale socket must not be confused with a live tunnel.
- Keep automatic unlink disabled initially; it can replace the pathname of another active connection. Only remove a confirmed stale socket owned by the current account, after checking that no forwarding session is active.
- Establishing the forward does not prove that the local socket service or GUI is available. The remote CLI must check its acknowledgement and use a timeout.
- With a fixed remote socket name, only the workstation associated with that name should receive requests. Multiple workstations should select distinct names explicitly.

## 5. Implementation

### 5.0 Feasibility spike — no custom binary

Run this on a trusted test server first. Use the `myserver` and `myserver-zed` aliases and private socket directory described in section 4. Replace illustrative UIDs, Zed executable, project path and aliases with actual values. Keep a plain SSH bootstrap session open if the remote runtime directory exists only while logged in. Use a user-owned private directory on a server-local filesystem if that is more reliable.

**A. Verify systemd activation locally.** Create the socket unit shown in section 6.1 and temporarily use this service template instead of the Rust receiver:

```ini
[Unit]
Description=Zed remote open feasibility probe

[Service]
Type=exec
ExecStart=/absolute/path/to/zed-open-probe
StandardInput=socket
StandardOutput=socket
StandardError=journal
RuntimeMaxSec=12s
UMask=0077
```

Create the executable `zed-open-probe` at the configured path. This temporary POSIX shell script is a service executable, not an interactive shell snippet. Substitute the absolute paths of `sh`, `systemd-run` and Zed on the workstation (or generate it with Nix `writeShellScript`). The project target is fixed locally so that the probe cannot launch arbitrary paths or hosts.

```sh
#!/bin/sh
IFS= read -r request || exit 1
case "$request" in
    PING)
        printf 'OK\n'
        ;;
    OPEN)
        if /absolute/path/to/systemd-run --user --quiet --collect \
            --property=Type=exec -- /absolute/path/to/zed \
            'ssh://myserver-zed/home/alice/projects/myproject' >&2; then
            printf 'OK\n'
        else
            printf 'ERR LAUNCH_FAILED\n'
        fi
        ;;
    *)
        printf 'ERR INVALID_REQUEST\n'
        ;;
esac
```

This probe is not the final bounded protocol implementation. Keep it private, and remove it after the spike. Its service execution deadline bounds stalled reads; production code must also bound message sizes and enforce its own deadline.

Reload and start the socket, then use `socat` (available via `nix shell nixpkgs#socat` on NixOS):

```fish
systemctl --user daemon-reload
systemctl --user start zed-open-myserver.socket
printf 'PING\n' | socat -t 12 - "UNIX-CONNECT:$XDG_RUNTIME_DIR/zed-open/myserver.sock"
```

Expected: `OK`. Check the journal and confirm the request service exits while the socket remains active. No application receiver should remain running.

**B. Verify the callback over SSH.** With the forwarding alias configured and the remote private directory provisioned, connect from the workstation:

```fish
ssh myserver
```

On the remote server (where `socat` must also be installed):

```fish
printf 'PING\n' | socat -t 12 - UNIX-CONNECT:/run/user/1001/zed-open/workstation.sock
```

Expected: `OK`. Confirm owner-only access to the remote socket and inspect the local journal. If the forward cannot be established, diagnose forwarding policy, directory availability and stale socket ownership before proceeding. Do not bypass an administrator's forwarding restrictions.

**C. Verify the actual GUI launch.** First ensure `zed ssh://myserver-zed/home/alice/projects/myproject` works from the local terminal. Then close Zed and send the fixed request from the remote shell:

```fish
printf 'OPEN\n' | socat -t 12 - UNIX-CONNECT:/run/user/1001/zed-open/workstation.sock
```

Expected: `OK` indicates the transient launch was submitted; independently confirm Zed opens the correct remote project, remains running after the request handler exits, and can reconnect after closing the original SSH shell. Repeat with Zed already running. Inspect the user manager environment if cold launch fails.

**D. Test reconnection and failure cases.** Close the forwarding session, attempt a request (it must fail), and reconnect. Record whether the remote socket is removed or needs cleanup. Test a second SSH session, a stopped local socket, and a different remote user if authorized. Establish which limitations actually matter before adding automation.

**Gate:** proceed to the Rust CLI only after A–C pass. If A or C fails, investigate systemd or Zed integration; Tailcat will not solve those failures. If B fails due to an approved environment constraint that cannot be addressed, reconsider the callback transport with the administrator. The initial prototype uses `socat` solely as a diagnostic client, not as a permanent dependency.


### 5.1 Components

Implement a small Rust CLI, tentatively named `zed-remote-open`, with two subcommands:

```text
zed-remote-open send --socket <remote-socket> [path]
zed-remote-open receive --ssh-host <configured-alias> --zed <absolute-executable>
```

`send` is installed on the remote server. `receive` runs on the workstation, once per accepted connection. A single binary keeps the protocol and validation in one place. Use synchronous I/O and standard-library Unix sockets; no async runtime, web framework or long-lived daemon is necessary. A small dependency for argument parsing or URI construction is acceptable only if justified.

Suggested repository layout:

```text
zed-remote-open/
  Cargo.toml
  Cargo.lock
  src/main.rs
  src/protocol.rs
  src/send.rs
  src/receive.rs
  tests/
  nix/package.nix
  nix/home-manager.nix
  flake.nix
  README.md
```

### 5.2 Remote sender

The sender must:

1. Default to `.` when no path is specified; resolve relative paths on the remote machine to an absolute path. Initially support one existing file or directory; report missing paths and non-UTF-8 paths clearly. Decide whether canonicalization should resolve symlinks, and document the choice (initial recommendation: canonicalize).
2. Reject embedded newline, carriage return and NUL characters, and enforce the message size limit.
3. Connect to the explicitly configured Unix socket. Use a bounded connection/request timeout; Rust's standard `UnixStream::connect` does not itself expose a portable connect-timeout parameter, so implement a bounded connect where needed or use a tested OS-level mechanism.
4. Send one request, flush and shut down the write half of the connection.
5. Read a bounded response. Exit successfully only on a valid `OK` response; report rejection, timeout, missing socket or connection refusal on stderr with a nonzero exit status.

Expose the desired command on the remote host using fish. For example, `~/.config/fish/functions/zed.fish`:

```fish
function zed --description 'Open remote path in local Zed'
    if not set -q ZED_REMOTE_SOCKET[1]
        echo 'ZED_REMOTE_SOCKET is not configured' >&2
        return 1
    end
    command zed-remote-open send --socket "$ZED_REMOTE_SOCKET" -- $argv
end
```

Set the socket path in the remote shell configuration or via a session-specific setup mechanism:

```fish
set -gx ZED_REMOTE_SOCKET /run/user/1001/zed-open/workstation.sock
```

Do not infer the workstation from `SSH_CONNECTION`, reverse DNS or a remote hostname. These values cannot reliably identify the local SSH alias, especially with jump hosts or multiple workstations. The local handler owns the target mapping. A fixed environment variable is sufficient for a one-workstation MVP; for multiple workstations use explicit per-session selection before automating discovery.

### 5.3 Minimal protocol (v1)

One request per connection. UTF-8 text, LF termination, no JSON or HTTP:

```text
Client -> server: /home/alice/projects/myproject\n
Server -> client: OK\n
```

On error:

```text
ERR INVALID_PATH\n
ERR TOO_LARGE\n
ERR LAUNCH_FAILED\n
```

Protocol rules:

- Request is a single absolute path, at most 8 KiB including the terminating LF. No extra lines or trailing payload. The sender half-closes its write stream, allowing the receiver to detect trailing bytes and incomplete requests without waiting indefinitely.
- Receiver validates framing, UTF-8, absolute path and forbidden control characters before taking action. Reject malformed, oversized or incomplete requests. Do not trim valid spaces from filenames.
- Response is one line, at most 256 bytes. Use stable error codes; keep detailed diagnostics in the local journal.
- `OK` means the local launch was accepted, not that Zed connected successfully or that the remote project finished loading.
- A suggested initial timeout is 5 seconds for reading a complete request and 15 seconds for the client transaction; the service's execution deadline must be aligned with these values. Enforce an overall deadline as well as per-read limits to avoid slow-drip requests.
- No automatic retries after an ambiguous acknowledgement failure: the launch may already have occurred.

Initially support paths containing spaces and Unicode if the installed Zed CLI round-trips them correctly. Validate URI construction for reserved characters (`#`, `?`, `%`, colon) with real Zed; do not assume conventional percent decoding or SCP-style parsing is implemented identically. Reject unsupported cases explicitly until verified. File/line/column syntax, multiple paths, non-existent files and Zed CLI flags are follow-up features, not part of v1.

### 5.4 Local receiver

The receiver is activated by systemd with the accepted stream connected to stdin and stdout. It must:

1. Read and validate exactly one bounded request.
2. Construct the remote target using the locally configured SSH alias (e.g. `ssh://myserver-zed/home/alice/projects/myproject`). Never accept an arbitrary host, command, executable or CLI option from the remote request.
3. Launch the configured local Zed executable with the target as exactly one argument, without invoking a shell or interpolating executable command strings.
4. Keep stdout exclusively for protocol replies and send diagnostics to stderr/the journal.
5. Return the acknowledgement and exit.

Avoid spawning a long-lived Zed process directly inside the one-shot receiver's cgroup: systemd can terminate remaining child processes when that service exits. Use an independent user service for the Zed CLI invocation. A suitable initial launch strategy is:

```fish
systemd-run --user --quiet --collect --property=Type=exec -- \
    /absolute/path/to/zed 'ssh://myserver-zed/home/alice/projects/myproject'
```

Invoke `systemd-run` via Rust `Command` with separate arguments and null/redirected stdin; capture diagnostics independently of the protocol socket. Wait for the launch command to report its result before replying. `Type=exec` allows startup to detect executable failures but does not confirm that the Zed CLI or SSH connection succeeded later. Avoid `--wait`, as it could block for the GUI lifetime. Let systemd generate a unique transient unit name for each invocation.

Verify cold-start, already-running Zed and GUI shutdown behaviour on the target compositor. If the installed Zed CLI offers a reliable IPC-only launch path, it can replace transient services in a later revision after lifecycle tests.

## 6. systemd socket activation and Home Manager

### 6.1 Reference units

Create a socket/service pair for each configured SSH alias. Example local user units:

`zed-open-myserver.socket`

```ini
[Unit]
Description=Zed remote open socket for myserver

[Socket]
ListenStream=%t/zed-open/myserver.sock
Accept=yes
SocketMode=0600
DirectoryMode=0700
RemoveOnStop=yes
MaxConnections=8

[Install]
WantedBy=sockets.target
```

`zed-open-myserver@.service`

```ini
[Unit]
Description=Handle a Zed remote open request for myserver

[Service]
Type=exec
ExecStart=/absolute/path/to/zed-remote-open receive --ssh-host myserver-zed --zed /absolute/path/to/zed
StandardInput=socket
StandardOutput=socket
StandardError=journal
RuntimeMaxSec=12s
UMask=0077
```

`Accept=yes` starts a template service instance per accepted connection. `%t` resolves to the local user runtime directory. The receiver runs as the desktop user, not root. `RuntimeMaxSec` provides a backstop against blocked handlers; it does not replace bounded protocol I/O. Review systemd's activation rate limits as part of testing.

Start and inspect the socket on a non-declarative test machine:

```fish
systemctl --user daemon-reload
systemctl --user enable --now zed-open-myserver.socket
systemctl --user status zed-open-myserver.socket
journalctl --user -u 'zed-open-myserver@*.service'
```

### 6.2 Declarative Home Manager configuration

Once the binary is packaged, the equivalent Home Manager configuration can be generated per target. The following is an illustrative module fragment; `zedRemoteOpen` and `zedPackage` are package derivations provided by the caller. Check actual executable names (e.g. `zed` versus `zeditor`) and the pinned Home Manager version before deployment.

```nix
{ zedRemoteOpen, zedPackage, ... }:
{
  systemd.user.sockets.zed-open-myserver = {
    Unit.Description = "Zed remote open socket for myserver";
    Socket = {
      ListenStream = "%t/zed-open/myserver.sock";
      Accept = true;
      SocketMode = "0600";
      DirectoryMode = "0700";
      RemoveOnStop = true;
      MaxConnections = 8;
    };
    Install.WantedBy = [ "sockets.target" ];
  };

  systemd.user.services."zed-open-myserver@" = {
    Unit.Description = "Handle Zed remote open request";
    Service = {
      Type = "exec";
      ExecStart = "${zedRemoteOpen}/bin/zed-remote-open receive --ssh-host myserver-zed --zed ${zedPackage}/bin/zed";
      StandardInput = "socket";
      StandardOutput = "socket";
      StandardError = "journal";
      RuntimeMaxSec = "12s";
      UMask = "0077";
    };
  };
}
```

The production module should also pass an absolute path to the systemd-run executable (or wrap the helper with a controlled PATH), rather than rely on an interactive shell's PATH.

Proposed module interface (not an existing Home Manager option):

```nix
services.zedRemoteOpen = {
  enable = true;
  targets.myserver = {
    sshHost = "myserver-zed";
    remoteSocket = "/run/user/1001/zed-open/workstation.sock";
  };
};
```

Generate the local socket and service units from the target definitions. Optionally generate the interactive SSH forwarding entry through `programs.ssh`, with a clear distinction between interactive and native Zed aliases. Avoid taking over users' unrelated SSH settings. Validate safe target identifiers and socket path lengths during Nix evaluation where possible.

Package the Rust binary with `buildRustPackage`, a committed lockfile and reproducible builds. The remote sender can be installed from the same package on NixOS or copied as a compatible Linux binary to non-Nix hosts. Do not assume a Nix-built executable is portable to hosts without its Nix store dependencies; offer a tested portable build if needed.

### 6.3 Desktop environment

The systemd user manager must have access to the graphical session's environment: `WAYLAND_DISPLAY`, `DISPLAY` if needed, `XDG_RUNTIME_DIR`, and any required D-Bus/session variables. This matters when Zed is not already running. On Hyprland with UWSM, verify that the relevant variables are propagated rather than adding unconditional environment imports or hard-coded display names.

```fish
systemctl --user show-environment | grep -E '^(WAYLAND_DISPLAY|DISPLAY|XDG_RUNTIME_DIR|DBUS_SESSION_BUS_ADDRESS)='
```

Do not import arbitrary environment variables from the remote requester. Test behaviour without a graphical session; return a clear failure if launch cannot be accepted and do not silently start a GUI in the wrong session. If necessary, bind the listener lifecycle to the graphical session instead of `sockets.target`.

## 7. Security and trust boundary

Unix sockets remove the need for a network listener and allow filesystem-based access control. They are not equivalent to application-level authentication.

| Threat or failure | Mitigation |
| --- | --- |
| Other users on a shared server send requests | Private `0700` directory, owner-only socket, verify actual ownership/mode on Linux |
| Remote process selects arbitrary SSH destinations | One configured target per local listener; request contains a path only |
| Shell/argument injection | Direct executable invocation; target passed as one argument; no shell evaluation |
| Resource exhaustion | Bounded messages, deadlines, concurrent connection limit and activation rate limits |
| Stale or conflicting remote socket | Fail on forward setup errors; explicit stale-socket cleanup; distinct workstation socket names |
| Compromised remote account or server | Enable forwarding only for trusted targets; remote account/root can still trigger local Zed operations |
| Accidental disclosure | No agent forwarding required; avoid logging complete paths by default; keep logs local |

A remote process running under the same account, or an administrator/root on that server, may be able to use the socket. In particular, SSH encryption does not protect the workstation from a compromised SSH endpoint. Opening a project may trigger Zed's normal remote tooling and workspace behaviour; do not automatically trust arbitrary projects. If the threat model requires approval for each launch, add a local confirmation step or do not enable the bridge on that host. A token stored on the same compromised remote account would not solve that threat.

The design must not require agent forwarding, X11 forwarding, privileged services, TCP ports, or changes to Zed itself.

## 8. Implementation milestones

| Phase | Deliverable | Exit criterion |
| --- | --- | --- |
| 0. Feasibility spike | Hand-configured socket units, SSH aliases and a temporary handler | A remote request opens a real project in local Zed, including cold start; no port is opened |
| 1. CLI and protocol | Small Rust sender/receiver, bounded framing, errors and tests | Local Unix-socket integration tests pass; malformed requests never launch anything |
| 2. Launch integration | Fixed target mapping and transient systemd launch | Correct remote project opens; receiver exits without killing Zed; GUI environment works |
| 3. Nix integration | Package, Home Manager module and fish wrapper | Reproducible installation, declarative activation, successful reconnect after reboot |
| 4. Hardening and documentation | Shared-host permissions, failure handling and troubleshooting | End-to-end and negative acceptance tests pass |
| 5. Optional enhancements | Multiplexing, workstation selection, line/column navigation | Implement only after MVP is stable |

Follow the staged feasibility spike in section 5.0. Do not deploy the temporary handler on shared servers. Avoid implementing Rust, Nix packaging or alternate transports until the basic callback and GUI launch have been demonstrated.

## 9. Testing and acceptance criteria

### Automated tests

- Protocol parsing: empty, incomplete, oversized, non-UTF-8, multiple requests, forbidden control characters, absolute versus relative paths, spaces and Unicode; assert bounded memory use and overall timeout.
- Sender: default path, relative/absolute paths, symlink behaviour, missing socket, stale socket, refused connection, acknowledgement timeout and malformed response.
- Receiver: mock Zed/systemd-run executables; assert exact argument vector, fixed target, no shell execution, no launch for invalid input and correct response on launch failure.
- Integration: use temporary Unix sockets with private permissions; test concurrent requests and request half-close/response delivery.
- Build: `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test --locked`, and Nix package/module evaluation.

### End-to-end tests on NixOS and a Linux SSH server

| Test | Expected result |
| --- | --- |
| `ssh myserver; cd ~/projects/myproject; zed .` | Local Zed opens the correct remote project |
| `zed src/main.rs` | Correct remote file opens |
| File or directory containing spaces/Unicode | Correct path or explicit documented rejection; no accidental path change |
| Zed initially closed | Local GUI starts and remains running after the handler exits |
| Zed already open | Existing Zed process receives the request normally |
| Close original SSH session after Zed connects | Zed's independent remote session continues |
| Local listener stopped or tunnel stale | Remote command reports failure promptly |
| SSH server rejects StreamLocal forwarding | Interactive alias fails at connection setup, with useful SSH diagnostics |
| Another remote user tries the socket | Access denied under ordinary Linux permissions |
| Two configured remote hosts | Each request opens only the target associated with its local socket |
| Second interactive connection to same socket | Defined failure or explicitly configured master reuse; no silent reassignment |
| Reboot/relogin on either side | Socket directories and user units are restored through documented steps |
| Local GUI environment unavailable | Clear failure or documented launch acceptance limitation; no hang |

Inspect listening sockets and permissions on both machines:

```fish
ss -xl | grep zed-open
stat -c '%a %U %n' /run/user/1001/zed-open /run/user/1001/zed-open/workstation.sock
```

Verify the bridge introduces no TCP listening socket, and verify Zed's alias does not inherit the reverse forward. Zed's native SSH connection will still use SSH networking as usual.

## 10. Deferred alternative: Tailcat

Revision 2 documented an authenticated Tailcat `serve exec` callback, a persistent workstation identity, client allowlisting and peer-key-to-SSH-alias mapping. Retain that design as a separate fallback rather than building two transports now.

Reconsider it only for concrete blockers such as incompatible StreamLocal forwarding, remote socket lifecycle that cannot be made reliable, or a genuine need to launch Zed without an active SSH session. Its persistent listener, relay reachability, key provisioning and separate security-policy approval are disadvantages for this use case. A Unix socket downstream of Tailcat does not remove the need for the Tailcat transport to be running. Do not introduce a second wake-up service merely to avoid a resident Tailcat process; that would defeat the simplicity objective.

Both architectures can share a path parser and Zed launcher if a second transport becomes necessary. Keep authentication/target resolution transport-specific. No automatic fallback or downgrade in the MVP.

## 11. Scope and outstanding decisions

The MVP targets a Linux workstation using systemd (especially NixOS/Home Manager), a Linux SSH server with OpenSSH StreamLocal forwarding, one active forwarding session per workstation/target, and one existing file or directory per invocation.

Not included initially: Windows/macOS listeners, compatibility with KurtPreston's TCP protocol, a GUI configuration tool, arbitrary remote CLI options, automatic multi-workstation discovery, multiple arguments, line/column navigation, or changes to Zed upstream.

Decisions made for this plan: shell and socat feasibility probe before Rust, a path-only production protocol, locally pinned SSH aliases, socket activation rather than a persistent daemon, and Tailcat deferred outside the MVP. They can be revisited if a simpler implementation proves sufficient.

**Validation status:** This document is a design and implementation plan, not a completed or tested implementation. The underlying OpenSSH, systemd and Zed capabilities are documented. End-to-end forwarding, Zed's handling of path escaping, Home Manager module evaluation, GUI lifecycle, and server runtime-directory availability remain to be verified in the target environment. On a managed server, forwarding policy and runtime-directory behaviour may block deployment without administrator support.

## References

- [Zed remote development documentation](https://zed.dev/docs/remote-development) — native SSH CLI syntax, supported options and limitations.
- [KurtPreston/zed-remote-open](https://github.com/KurtPreston/zed-remote-open) and its [protocol specification](https://github.com/KurtPreston/zed-remote-open/blob/main/docs/PROTOCOL.md) — reference implementation and inspiration.
- [OpenSSH ssh_config(5)](https://man.openbsd.org/ssh_config) — RemoteForward and ExitOnForwardFailure.
- [OpenSSH sshd_config(5)](https://man.openbsd.org/sshd_config) — server-side StreamLocal forwarding, socket masks and unlink policy.
- [systemd.socket(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.socket.html) — Unix sockets and per-connection activation.
- [systemd.exec(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html) — accepted socket stdin/stdout and execution environment.
- [systemd-run(1)](https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html) — transient user services.
- [Home Manager option search](https://home-manager-options.extranix.com/) — verify options against the pinned Home Manager revision.

- [Tailcat repository](https://github.com/tailscale/tailcat) — deferred alternative; distinguish the persistent transport from its per-connection handler.
