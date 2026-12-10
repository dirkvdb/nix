# zed-remote-open: open a path on an SSH server in the Zed GUI of the workstation
# the SSH session came from. The server-side `send` writes one absolute path to a
# reverse-forwarded Unix socket; the workstation-side `receive` is activated by
# systemd once per connection and launches `zed ssh://user@host:port<path>`.
#
# The request carries only the path. The receiver learns the host from the local
# ssh process at the other end of the connection: systemd names the service
# instance after the peer PID, and that ssh recorded its user, host alias and port
# with `register` (ssh's LocalCommand) when it connected. A server therefore cannot
# choose which host is opened, and no host has to be configured.
#
# Protocol (v1): one request per connection, UTF-8, LF-terminated.
#   client -> server: /absolute/path\n      (at most 8 KiB including the LF)
#   server -> client: OK\n | ERR <CODE>\n   (at most 256 bytes)
# OK means the local launch was accepted, not that Zed finished connecting.

set -g max_request 8192
set -g max_response 256
set -g read_timeout 5
set -g client_timeout 15
set -g launch_timeout 5
set -g tmpfiles

function __zro_cleanup --on-event fish_exit
    test (count $tmpfiles) -gt 0; and rm -f -- $tmpfiles
end

function __zro_tmpfile
    set -l file (mktemp); or return 1
    set -ga tmpfiles $file
    echo $file
end

function __zro_die
    printf 'zed-remote-open: %s\n' $argv >&2
    exit 1
end

function __zro_usage
    printf '%s\n' \
        'Usage:' \
        '  zed-remote-open send [--socket PATH|WORKSTATION] [--] [PATH]' \
        '  zed-remote-open clean [--socket PATH]' \
        '  zed-remote-open register USER HOST PORT' \
        '  zed-remote-open receive --peer INSTANCE --zed EXECUTABLE [--systemd-run EXECUTABLE] [--log-paths]' \
        '' \
        'send     Open PATH (default: .) in the Zed of a connected workstation. The socket' \
        '         is --socket (a path, or a workstation name), else $ZED_REMOTE_SOCKET,' \
        '         else the only live $XDG_RUNTIME_DIR/zed-open-<workstation>.sock.' \
        'clean    Remove stale sockets: owned by you and refusing connections.' \
        'register Workstation side, run by ssh as LocalCommand (%r %n %p).' \
        'receive  Workstation side, run by a systemd socket unit with Accept=yes.' >&2
end

# ---------------------------------------------------------------- server side

# Socket files in the runtime directory, live or stale. Workstations name theirs
# zed-open-<hostname>.sock (ssh's %L), so concurrent workstations do not collide.
function __zro_socket_files
    set -q XDG_RUNTIME_DIR[1]; or return
    for socket in $XDG_RUNTIME_DIR/zed-open-*.sock
        test -S $socket; and echo $socket
    end
end

# Whether a process listens on the socket. OpenSSH leaves the file behind when the
# session ends, but only a bound listener appears in /proc/net/unix, so this tells
# live from stale without connecting. Status 2 where /proc/net/unix is unavailable.
function __zro_is_listening --argument-names socket
    test -r /proc/net/unix; or return 2
    # Num RefCount Protocol Flags Type St Inode Path; listeners have __SO_ACCEPTCON.
    contains -- $socket (string match -r --groups-only '^\S+: \S+ \S+ 00010000 \S+ \S+ \S+ (.+)$' </proc/net/unix)
end

function __zro_candidates
    for socket in (__zro_socket_files)
        __zro_is_listening $socket
        test $status -ne 1; and echo $socket
    end
end

# Connects without sending a request; prints `live`, `stale` or `error`.
function __zro_probe --argument-names socket
    set -l err (LC_ALL=C timeout 2 socat -u /dev/null UNIX-CONNECT:$socket 2>&1 | string collect)
    if test $pipestatus[1] -eq 0
        echo live
    else if string match -q '*Connection refused*' -- $err
        echo stale
    else
        echo error
    end
end

function __zro_send
    argparse --name='zed-remote-open send' 's/socket=' -- $argv; or exit 2
    test (count $argv) -le 1; or __zro_die 'only one path is supported'

    set -l target .
    test (count $argv) -eq 1; and set target $argv[1]
    test -e "$target"; or __zro_die "no such file or directory: $target"

    # Canonical (symlinks resolved) absolute path on this server.
    set -l abs (path resolve -- $target)
    string match -qr '[\x01-\x1f\x7f]' -- $abs
    and __zro_die 'paths containing control characters are not supported'
    printf '%s\n' $abs | LC_ALL=C.UTF-8 grep -aqxv '.*'
    and __zro_die 'paths that are not valid UTF-8 are not supported'
    set -l size (printf '%s\n' $abs | wc -c | string trim)
    test $size -le $max_request
    or __zro_die "path is too long ($size bytes, limit $max_request)"

    set -l socket $_flag_socket
    if test -z "$socket"; and set -q ZED_REMOTE_SOCKET[1]
        set socket $ZED_REMOTE_SOCKET
    end
    # A bare name selects that workstation's socket.
    if test -n "$socket"; and not string match -q '*/*' -- $socket
        set socket $XDG_RUNTIME_DIR/zed-open-$socket.sock
    end
    if test -z "$socket"
        set -l candidates (__zro_candidates)
        switch (count $candidates)
            case 0
                if test (count (__zro_socket_files)) -gt 0
                    __zro_die 'only stale sockets found: no SSH session is forwarding one.' \
                        'Run `zed-remote-open clean`, then reconnect over SSH.'
                end
                __zro_die 'no forwarded socket found in $XDG_RUNTIME_DIR.' \
                    'Connect from a workstation with zed-remote-open enabled.'
            case 1
                set socket $candidates
            case '*'
                set -l names (string replace -r '^.*/zed-open-(.*)\.sock$' '$1' -- $candidates)
                __zro_die 'several workstations are connected; pick one with --socket NAME or ZED_REMOTE_SOCKET:' $names
        end
    end
    test -S "$socket"
    or __zro_die "no socket at $socket (is this SSH session forwarding it?)"

    set -l errfile (__zro_tmpfile); or __zro_die 'cannot create a temporary file'
    # socat half-closes after the request and waits for the reply; timeout bounds the
    # whole transaction, head bounds the reply size.
    set -l reply (printf '%s\n' $abs \
        | LC_ALL=C timeout $client_timeout socat -t $client_timeout -T $client_timeout - UNIX-CONNECT:$socket 2>$errfile \
        | head -c (math $max_response + 1) | string collect -N)

    if test "$reply" = "OK"\n
        return 0
    end

    if test -z "$reply"
        set -l err (string collect <$errfile)
        if string match -q '*Connection refused*' -- $err
            __zro_die "$socket is stale: no SSH session is forwarding it." \
                'Run `zed-remote-open clean`, then reconnect over SSH.'
        else if test -n "$err"
            __zro_die "cannot reach the workstation: $err"
        end
        # No acknowledgement: do not retry, the launch may already have happened.
        __zro_die 'no reply from the workstation (its zed-open socket is not listening, or the request timed out)'
    end

    set -l code (string match -r --groups-only '^ERR ([A-Z_]+)\n$' -- $reply)
    switch "$code"
        case INVALID_PATH
            __zro_die 'the workstation rejected the path'
        case INVALID_REQUEST
            __zro_die 'the workstation rejected the request as malformed'
        case TOO_LARGE
            __zro_die 'the workstation rejected the request as too large'
        case TIMEOUT
            __zro_die 'the workstation timed out reading the request'
        case NO_GRAPHICAL_SESSION
            __zro_die 'the workstation has no graphical session to open Zed in'
        case LAUNCH_FAILED
            __zro_die 'the workstation failed to launch Zed (see `journalctl --user -u "zed-open-*"` there)'
        case ''
            __zro_die 'malformed reply from the workstation'
        case '*'
            __zro_die "the workstation reported an error: $code"
    end
end

function __zro_clean
    argparse --name='zed-remote-open clean' 's/socket=' -- $argv; or exit 2
    test (count $argv) -eq 0; or __zro_die 'unexpected arguments:' $argv

    set -l sockets $_flag_socket
    test (count $sockets) -gt 0; or set sockets (__zro_socket_files)
    if test (count $sockets) -eq 0
        echo 'no zed-open sockets found'
        return 0
    end

    for socket in $sockets
        if not test -S $socket
            echo "skipped $socket: not a socket"
        else if not test -O $socket
            echo "skipped $socket: not owned by you"
        else if __zro_is_listening $socket
            echo "kept $socket: an SSH session is forwarding it"
        else
            switch (__zro_probe $socket)
                case stale
                    rm -f -- $socket; and echo "removed stale $socket"
                case live
                    echo "kept $socket: an SSH session is forwarding it"
                case '*'
                    echo "kept $socket: could not probe it"
            end
        end
    end
end

# ----------------------------------------------------------- workstation side

# stdout is the client connection: write exactly one reply line, then stop.
function __zro_reply
    printf '%s\n' $argv[1]
    exit 0
end

# stderr goes to the journal.
function __zro_log
    printf '%s\n' "$argv" >&2
end

function __zro_reject --argument-names code reason
    __zro_log "rejected request: $reason"
    __zro_reply "ERR $code"
end

function __zro_sessions_dir
    set -l runtime $XDG_RUNTIME_DIR
    test -n "$runtime"; or set runtime /run/user/(id -u)
    echo $runtime/zed-open/sessions
end

# Start time of a process (field 22 of /proc/PID/stat, counted after the
# parenthesised command name). With the PID it identifies the process even after
# the PID is reused.
function __zro_starttime --argument-names pid
    string match -qr '^[0-9]+$' -- "$pid"; and test -r /proc/$pid/stat; or return 1
    set -l fields (string split ' ' -- (string replace -r '^.*\) ' '' -- (string collect </proc/$pid/stat)))
    test -n "$fields[20]"; or return 1
    echo $fields[20]
end

function __zro_ssh_ancestor
    set -l pid $fish_pid
    for i in (seq 8)
        set pid (string match -r --groups-only '^PPid:\s+([0-9]+)' </proc/$pid/status 2>/dev/null)
        test -n "$pid"; and test $pid -gt 1; or return 1
        if test (string collect </proc/$pid/comm) = ssh
            echo $pid
            return 0
        end
    end
    return 1
end

# Records which host the calling ssh process connected to, for `receive`. Run by
# ssh as `LocalCommand zed-remote-open register %r %n %p` (user, host as given on
# the command line, port), so the values come from ssh, never from the server.
function __zro_register
    test (count $argv) -eq 3; or __zro_die 'usage: zed-remote-open register USER HOST PORT'
    set -l user $argv[1]
    set -l host $argv[2]
    set -l port $argv[3]
    string match -qr '^[A-Za-z0-9._][A-Za-z0-9._@\\-]*$' -- $user; or __zro_die "unsupported user name '$user'"
    string match -qr '^[A-Za-z0-9][A-Za-z0-9._-]*$' -- $host; or __zro_die "unsupported host '$host'"
    string match -qr '^[0-9]{1,5}$' -- $port; or __zro_die "invalid port '$port'"

    set -l ssh_pid (__zro_ssh_ancestor); or __zro_die 'not run by ssh (LocalCommand)'
    set -l start (__zro_starttime $ssh_pid); or __zro_die "cannot read process $ssh_pid"

    set -l dir (__zro_sessions_dir)
    mkdir -p -m 700 $dir; or __zro_die "cannot create $dir"

    # Forget sessions whose ssh has exited.
    for file in $dir/*
        set -l pid (path basename -- $file)
        set -l recorded (head -n 1 $file 2>/dev/null)
        test "$recorded" = "$(__zro_starttime $pid)"; or rm -f -- $file
    end

    set -l tmp (mktemp -p $dir .register.XXXXXX); or __zro_die "cannot write to $dir"
    printf '%s\n' $start $user $host $port >$tmp
    and mv -f -- $tmp $dir/$ssh_pid
    or begin
        rm -f -- $tmp
        __zro_die "cannot write to $dir"
    end
end

function __zro_receive
    argparse --name='zed-remote-open receive' 'peer=' 'zed=' 'systemd-run=' log-paths -- $argv
    or __zro_reply 'ERR LAUNCH_FAILED'

    set -l zed $_flag_zed
    set -l systemd_run $_flag_systemd_run
    test -n "$systemd_run"; or set systemd_run systemd-run

    if not string match -q '/*' -- "$zed"; or not test -x "$zed"
        __zro_reject LAUNCH_FAILED "--zed must be an absolute path to an executable, got '$zed'"
    end

    # Find the host before reading anything. Accept=yes names the instance after the
    # peer: <n>-<pid>-<uid> on older systemd, <n>-<cookie>-<pid>[_<pidfd id>]-<uid>
    # on newer. The peer is the local ssh process that carries the reverse forward.
    set -l peer (string match -r --groups-only '^[0-9]+-(?:[0-9]+-)?([0-9]+)(?:_[0-9]+)?-([0-9]+)$' -- "$_flag_peer")
    test (count $peer) -eq 2
    or __zro_reject UNKNOWN_SESSION "cannot parse the peer from '$_flag_peer'"
    test $peer[2] = (id -u); or __zro_reject UNKNOWN_SESSION "peer UID $peer[2] is not ours"
    set -l session (cat (__zro_sessions_dir)/$peer[1] 2>/dev/null)
    test (count $session) -eq 4; and test "$session[1]" = "$(__zro_starttime $peer[1])"
    or __zro_reject UNKNOWN_SESSION "process $peer[1] is not a registered ssh session"
    set -l user $session[2]
    set -l host $session[3]
    set -l port $session[4]

    set -l request (__zro_tmpfile)
    or __zro_reject LAUNCH_FAILED 'cannot create a temporary file'

    # Read until the client half-closes, at most one byte past the limit, with an
    # overall deadline (no slow-drip requests).
    timeout $read_timeout head -c (math $max_request + 1) >$request
    test $status -eq 124; and __zro_reject TIMEOUT "not complete within $read_timeout s"

    set -l size (wc -c <$request | string trim)
    test $size -gt 0; or __zro_reject INVALID_REQUEST 'empty (connection probe?)'
    test $size -le $max_request; or __zro_reject TOO_LARGE "more than $max_request bytes"
    test (tail -c 1 $request | od -An -tx1 | string trim) = 0a
    or __zro_reject INVALID_REQUEST 'incomplete (no terminating LF)'
    test (LC_ALL=C tr -dc '\n' <$request | wc -c | string trim) -eq 1
    or __zro_reject INVALID_REQUEST 'more than one line'
    test (LC_ALL=C tr -dc '\000-\011\013-\037\177' <$request | wc -c | string trim) -eq 0
    or __zro_reject INVALID_PATH 'control characters'
    LC_ALL=C.UTF-8 grep -aqxv '.*' $request
    test $status -eq 1; or __zro_reject INVALID_PATH 'not valid UTF-8'

    # Everything but the final LF; spaces are kept as they are.
    set -l path (head -c -1 $request | string collect)
    string match -q '/*' -- $path; or __zro_reject INVALID_PATH 'not an absolute path'

    set -l target "ssh://"(string escape --style=url -- $user)"@$host"
    test "$port" = 22; or set target "$target:$port"
    # Zed percent-decodes the path of ssh:// URLs once, so encode every byte other
    # than unreserved characters and '/': spaces, '#', '?', '%' and ':' survive.
    set -l url $target(string escape --style=url -- $path)

    if test -z "$WAYLAND_DISPLAY"; and test -z "$DISPLAY"
        __zro_reject NO_GRAPHICAL_SESSION 'neither WAYLAND_DISPLAY nor DISPLAY is set in the user manager'
    end

    if set -q _flag_log_paths
        __zro_log "opening $url"
    else
        __zro_log "opening a $size-byte path on $target"
    end

    # Run the Zed CLI as its own transient service so it outlives this handler. On a
    # cold start the CLI forks the GUI into that unit: ExitType=cgroup keeps the unit
    # (and Zed) running until the last process exits, instead of stopping it, and
    # killing the GUI, as soon as the CLI returns.
    timeout $launch_timeout $systemd_run --user --quiet --collect \
        --property=Type=exec --property=ExitType=cgroup \
        --description="Zed remote open ($host)" \
        -- $zed $url </dev/null >&2
    set -l st $status
    test $st -eq 0; or __zro_reject LAUNCH_FAILED "systemd-run exited with status $st"
    __zro_reply OK
end

# ----------------------------------------------------------------------- main

switch "$argv[1]"
    case send
        __zro_send $argv[2..]
    case clean
        __zro_clean $argv[2..]
    case register
        __zro_register $argv[2..]
    case receive
        __zro_receive $argv[2..]
    case help -h --help
        __zro_usage
    case '*'
        __zro_usage
        exit 2
end
