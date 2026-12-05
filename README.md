# xpra-docker

Seamless ("rootless") X11 application forwarding from a Linux host to a Mac
with [Xpra](https://xpra.org), with both the Xpra server and the Xpra client
running in containers.

## Why

For years I used NoMachine NX to show individual Linux X11 applications as
ordinary windows on my Mac. NX 3 is the last free version of the NX server that
supports rootless (windowless) sessions, and NoMachine player 5 is the last
client that still works with an NX 3 server. That client no longer runs on
macOS 27 (Golden Gate), even under Rosetta, so the NX setup is a dead end.

Xpra does the same job: each remote application appears as its own window, and
sessions survive disconnects. Getting a reliable Xpra setup took a few
workarounds, which is what this repository packages:

- **Current Xpra on the server.** Ubuntu 24.04 ships Xpra 3.1.5, which is long
  unsupported and incompatible with current clients. The image installs the
  Xpra 5.1 LTS packages from xpra.org instead, without touching the host.
- **Correct Option/Alt handling on the Mac.** The native macOS Xpra client
  sends Option and the key as separate events, so Alt shortcuts in Linux
  applications break. XQuartz with "Option keys send Alt_L and Alt_R" sends a
  real Alt modifier. So the client is the Linux Xpra client, running in a
  container and drawing through XQuartz.
- **SSH only.** The server listens on no network port. Clients reach it
  through SSH and `docker exec`, so access is controlled by SSH keys.

## How it works

```
Mac                                             Linux host
┌──────────────────────────────────┐            ┌────────────────────────────────────┐
│ XQuartz  ◄── /tmp/.X11-unix/X0   │            │ X11 apps ──► DISPLAY=:100           │
│              │                   │            │                 ▲                   │
│ client container                 │   SSH      │ server container (Xvfb + xpra)      │
│   xpra attach ssh://host/100 ────┼───────────►│   ▲                                 │
│   (macOS ssh-agent forwarded)    │            │   └─ ~/.xpra/run-xpra:               │
└──────────────────────────────────┘            │      docker exec -i xpra-server xpra │
                                                └────────────────────────────────────┘
```

- The server runs `xpra start :100` in a container under your own user ID.
  `~/.xpra` is mounted at the same path and used as `XDG_RUNTIME_DIR`, so the
  session socket and the display's Xauthority file (`~/.xpra/xpra/`) are
  visible on the host, and `/tmp/.X11-unix` is shared so host applications can
  draw on display `:100`.
- The client logs in to the host over SSH and runs `~/.xpra/run-xpra`, which
  runs Xpra's proxy inside the server container with `docker exec`. Server and
  client therefore always use the same Xpra version.
- `~/.xpra/xpra.conf` is read by both the server and the client, and turns off
  the features this setup doesn't use (audio, printing, webcam, notifications,
  D-Bus, mDNS, ...).

## Workarounds

Running the server and the client in containers needs a few tricks. Each one
is in the scripts; this explains why.

1. **The client container uses the Mac's hostname** (`xpra-client.sh`:
   `--name=$(hostname)`). Apple `container` uses the container name as its
   hostname. X11 cookies in `.Xauthority` are stored per hostname
   (`<mac-hostname>/unix:0`), so with the same hostname inside the container, the
   Mac's XQuartz cookie matches as is. No rewriting of the entry into a
   wildcard ("ffff") cookie is needed.

2. **The SSH agent is forwarded to a fixed socket path on the server**
   (`ssh -R <server path>:<client path>` instead of `ssh -A`). Programs
   running in the Xpra session (terminals, `git`, `ssh` to other machines)
   read `SSH_AUTH_SOCK` once, when they start, and keep running across
   detach and re-attach. With `ssh -A`, sshd creates the agent socket under
   the host's `/tmp/ssh-…/` with a new name for every connection, removes it
   when the connection ends, and it isn't visible inside the server container
   anyway. So after a re-attach, every program started earlier points at a
   socket that no longer exists.

   Forwarding the agent with `-R` to a fixed path inside the shared `~/.xpra`
   folder solves this: each attach recreates the socket at the same path, and
   the session's `SSH_AUTH_SOCK` always points there.

   - Server container: `-e SSH_AUTH_SOCK=$HOME/.xpra/ssh-agent.sock`, so
     everything started in the session uses the fixed path. Because the
     container runs as your own user (workaround 4), it can use the socket
     that sshd creates for you.
   - Server's sshd: `StreamLocalBindUnlink yes` in `/etc/ssh/sshd_config`, so
     a re-attach can replace the socket left behind by the previous
     connection. Without it, the forward fails because the path is taken.
   - Client: the other end of the forward must also be a fixed path.
     `container run --ssh` provides the Mac's agent at
     `/var/host-services/ssh-auth.sock` (the Mac's own `$SSH_AUTH_SOCK`
     changes with each login). That socket is owned by root with mode `0600`,
     which is why the client container runs as root (`-u 0:0`).

   For example, in the Xpra settings the client reads (`xpra.conf`):

   ```
   ssh = ssh -R /home/user/.xpra/ssh-agent.sock:/var/host-services/ssh-auth.sock
   ```

   The server path must be absolute: `~` is not expanded in `-R` socket paths.

3. **The server keeps its Xauthority file in the runtime folder**
   (`XPRA_PRIVATE_XAUTH=True`). By default Xpra writes the display's cookie
   to `~/.Xauthority`. In the server container only `~/.xpra` is mounted, so
   the home folder isn't writable and the real `~/.Xauthority` on the host
   stays untouched. With `XPRA_PRIVATE_XAUTH=True`, Xpra writes
   `$XDG_RUNTIME_DIR/xpra/Xauthority-100` instead, which is
   `~/.xpra/xpra/Xauthority-100`: inside the mounted folder, and readable by
   host applications through `XAUTHORITY`.

4. **The server container runs as your own user** (`xpra-server.sh`:
   `--user $(id -u)`, with the host's `/etc/passwd` mounted read-only so the
   ID has a name and a home folder). Everything the server creates in
   `~/.xpra` (the session socket and `Xauthority-100`) is owned by you rather
   than by root or the image's default user. So on the host you can read the
   cookie, or merge it into your own `~/.Xauthority`, without `sudo` or `su`:

   ```bash
   xauth merge ~/.xpra/xpra/Xauthority-100
   ```

5. **Xpra runs only inside the server container, through `~/.xpra/run-xpra`.**
   Xpra does not need to be installed on the host. `xpra attach ssh://…`
   logs in over SSH and looks for a program to run its proxy; one of the
   places it tries is `~/.xpra/run-xpra`, which here is
   `docker exec -i xpra-server xpra "$@"`. The `-i` is critical: the Xpra
   protocol is carried over the SSH session's standard input and output, and
   without `-i` the container's process gets no input and the connection
   closes at once. (`-t` must not be added either: a terminal would corrupt
   the binary stream.)

## Files

| File | Purpose |
|---|---|
| `Dockerfile` | Ubuntu 24.04 image with the Xpra 5.1 LTS server and client from xpra.org |
| `.github/workflows/docker.yml` | Builds the image for amd64 and arm64 and publishes `ghcr.io/ruitaodong/xpra-docker` |
| `xpra-server.sh` | Starts the server container on the Linux host |
| `.xpra/run-xpra` | Installed as `~/.xpra/run-xpra` on the host; SSH clients run Xpra through it |
| `.xpra/xpra.conf` | Shared Xpra settings for server and client |
| `xpra-client.sh` | Starts the client container on the Mac |

## Server (Linux host)

Requirements: Docker, and an SSH login for your user, who must be in the
`docker` group (`run-xpra` uses `docker exec`).

```bash
mkdir -p ~/.xpra
cp .xpra/run-xpra .xpra/xpra.conf ~/.xpra/
chmod +x ~/.xpra/run-xpra
./xpra-server.sh
```

Extra arguments are passed to `xpra start`, for example
`./xpra-server.sh --start=xterm`.

Run applications on the session from the host, either by pointing them at the
session's cookie file:

```bash
DISPLAY=:100 XAUTHORITY=~/.xpra/xpra/Xauthority-100 xterm &
```

or by merging the cookie into your `~/.Xauthority` once per server start
(a new server creates a new cookie), after which `DISPLAY=:100` is enough:

```bash
xauth merge ~/.xpra/xpra/Xauthority-100
DISPLAY=:100 xterm &
```

They keep running when no client is attached and reappear on the next attach.

Xpra does not need to be installed on the host, and is better left off it:
`xpra attach` tries `xpra` on the host's `PATH` before `~/.xpra/run-xpra`, so a
host installation would bypass the container.

## Client (Mac)

Requirements:

- Apple's [`container`](https://github.com/apple/container) CLI. The scripts
  call it as `docker`; `--ssh` (forwarding the macOS SSH agent) is a
  `container` option, so alias `docker` to `container`.
- XQuartz, with Settings → Input → "Option keys send Alt_L and Alt_R" enabled.
  The client draws through the XQuartz socket `/tmp/.X11-unix/X0`, so
  "Allow connections from network clients" is not needed.
- Your SSH key loaded in the macOS agent (`ssh-add -l`), for example with
  `ssh-add --apple-use-keychain ~/.ssh/<your-key>`.

> [!WARNING]
> **Plan to move away from Ed25519 keys.** In December 2026 the NSA urged an
> immediate transition to post-quantum cryptography, and OpenSSH's development
> branch now prefers the hybrid post-quantum `ssh-mldsa44-ed25519` signature,
> with plain Ed25519 ranked below it. Ed25519 keys keep working for now, but
> new keys should be `mldsa44-ed25519`
> (`ssh-keygen -t mldsa44-ed25519 -f ~/.ssh/<your-key>`).
>
> Every link in this setup must support the new key type before you switch:
> the Mac's `ssh-agent`, the `ssh` client inside the client container, and
> `sshd` on the Linux host. That means OpenSSH 10.6 or newer everywhere, and
> Ubuntu 24.04, the base of this image, still ships an older OpenSSH. Check
> each side with `ssh -Q key | grep mldsa44`. Add the new public key to
> `authorized_keys` next to the old one, and remove the Ed25519 line only
> after every client has switched.

Start the client container (it runs in the background, named after the Mac),
then attach:

```bash
./xpra-client.sh
docker exec -d "$(hostname)" xpra attach ssh://user@linux-host/100 --ssh=ssh
```

Stop the client container to detach; the session on the host keeps running.

## Tailscale

The same setup works away from home over [Tailscale](https://tailscale.com).
The host has the same name on the LAN and on the tailnet (its MagicDNS name),
so one address works everywhere:

```bash
docker exec -d "$(hostname)" xpra attach ssh://user@linux-host/100 --ssh=ssh
```

At home `linux-host` resolves to its LAN address; with Tailscale connected it
resolves to its tailnet address. The SSH host key is the same either way, so
one `known_hosts` entry covers both.

The client container needs no DNS settings for this. Apple `container` 1.5
follows the Mac's DNS as Tailscale connects and disconnects, so a running
client container resolves `linux-host` correctly before and after the switch.
Earlier versions could keep stale settings or lose connectivity after the
Mac's DNS changed; if names stop resolving inside the container, check
`container --version`.

## Building

The image is built and published by GitHub Actions on pushes to `master` and
on tags. To build it locally:

```bash
docker build -t xpra-docker .
docker build --build-arg XPRA_CHANNEL=xpra -t xpra-docker:6 .   # current 6.x instead of 5.1 LTS
```

## License

MIT. See [License.txt](License.txt).
