# osc-box

A podman container for openSUSE packaging: `osc`, `git` and `git-lfs` for
[src.opensuse.org](https://src.opensuse.org), and local `osc build` runs
inside a KVM virtual machine.

## Requirements

- podman and sudo
- `/dev/kvm` on the host (virtualization enabled in firmware)
- an openSUSE account (the same login works for OBS and src.opensuse.org)

## Install

```sh
git clone https://github.com/DaemonDisco/tumbleweed-osc-box.git ~/.local/share/osc-box
ln -s ~/.local/share/osc-box/osc-box ~/.local/bin/osc-box
```

The script finds its `Containerfile` through the symlink, so the clone can live anywhere.
The image is published to GitHub Container Registry as
`ghcr.io/daemondisco/tumbleweed-osc-box:latest`, rebuilt from `main` every week so it tracks
current Tumbleweed. `osc-box` pulls it the first time you run it, and falls back to building
 `localhost/osc-box:latest` from the local `Containerfile`.

## Usage

```sh
osc-box               # shell in /work (~/osc-work on the host)
osc-box <command...>  # run one command, e.g. osc-box osc results openSUSE:Factory <pkg>
osc-box --update      # pull the latest published image
osc-box --rebuild     # build localhost/osc-box:latest from this checkout's Containerfile
```

Inside the container, from a package checkout:

```sh
kvm-build                                   # openSUSE:Factory, repo "standard", x86_64
kvm-build standard x86_64 foo.spec --clean  # name the spec, pass extra osc build options
PROJECT=X11:Wayland kvm-build openSUSE_Tumbleweed x86_64
MEM=16384 DISK=30000 JOBS=16 kvm-build      # VM memory/disk in MB; jobs default to all CPUs
```

Built packages go to `/work/rpms/<spec name>`.

## Configuration

| Variable              | Default                                         | Notes |
|-----------------------|-------------------------------------------------|-------|
| `OSC_BOX_IMAGE`       | `ghcr.io/daemondisco/tumbleweed-osc-box:latest` | image to run; set to a branch tag (e.g. `:my-branch`) or `localhost/osc-box:latest` for a local build |
| `OSC_BOX_LOCAL_IMAGE` | `localhost/osc-box:latest`                      | image to build; *optional*, set to use a custom name |  
| `OSC_BOX_WORK`        | `~/osc-work`                                    | host directory mounted at `/work` |
| `OSC_BOX_CONF`        | `~/.config/osc-box`                             | host directory for `oscrc`, git config and `known_hosts` |

## First-run setup

Inside the container:

```sh
git config --global user.name "Your Name"
git config --global user.email you@example.com
```

### osc credentials (in memory only)

Create `~/.config/osc-box/oscrc` on the host:

```ini
[general]
apiurl = https://api.opensuse.org

[https://api.opensuse.org]
user = <OBS username>
credentials_mgr_class = osc.credentials.TransientCredentialsManager
```

osc asks for your password once per container session and never writes it to disk.

### git over SSH

`osc-box` shares the host's ssh-agent with the container, so the private key
never enters it. You need an agent running with `SSH_AUTH_SOCK` set in the
terminal you start `osc-box` from (see [Appendix](#appendix-ssh-agent-as-a-systemd-user-service)
if you don't have one).

1. Create a key, add the `.pub` at src.opensuse.org under **Settings → SSH / GPG Keys**,
   and load it with `ssh-add` on the host.
2. Trust the server's [published host key](https://src.opensuse.org/ADMIN/SSH-host-keys)
   (fingerprint `SHA256:xSb4tAF2lermLnaxLLgngbHB+wXipkpISeIi7+RQH8c`):
   ```sh
   echo 'src.opensuse.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFKNThLRPznU5Io1KrAYHmYpaoLQEMGM9nwpKyYQCkPx' \
     >> ~/.config/osc-box/known_hosts
   ```
3. Test with `ssh -T <user@host from the repo's Clone box>`, then clone with the SSH URL.

Alternative without SSH: an HTTPS token with only `write:repository` and an
expiry date, kept in memory with `git config --global credential.helper 'cache --timeout=3600'`.

## What's in the image

Besides `osc`, `build`, `git` and `git-lfs`, the image includes the OBS source services most packages use (`obs_scm`, `tar`, `recompress`, and `cargo_vendor`/`cargo_audit` for Rust), so `osc service runall` works locally. Documentation and non-English translations are left out to keep the image small.

## What persists

| Host                      | Container                         | Holds                                  |
|---------------------------|-----------------------------------|----------------------------------------|
| `~/osc-work`              | `/work`                           | checkouts, built RPMs in `rpms/`       |
| `~/.config/osc-box`       | `/root/.config/osc`               | `oscrc`, git config, `known_hosts`     |
| volume `osc-box-pkgcache` | `/var/tmp/osbuild-packagecache`   | downloaded build dependencies          |

Everything else is discarded when the container exits. Files the container
creates in those directories are handed back to your user on exit. Change the
host paths with `OSC_BOX_WORK` and `OSC_BOX_CONF`.

## Testing built packages

Install them in a throwaway rootless container, so nothing else installed can
hide a missing file:

```sh
podman run --rm -it -v ~/osc-work/rpms/<pkg>:/rpms:Z,ro \
  registry.opensuse.org/opensuse/tumbleweed bash
# inside:
zypper -n in --no-recommends --allow-unsigned-rpm /rpms/<pkg>-*.rpm
```

Packages downloaded from an OBS project (`osc getbinaries`) are signed; import
the project's key instead of using `--allow-unsigned-rpm`:
`osc signkey <project> > key.asc && rpm --import key.asc`.

## Images and tags

Pushes to `main` publish `:latest`. Pushes to any other branch publish a tag named
after the branch, which is deleted when the branch is. To try a branch build:
`OSC_BOX_IMAGE=ghcr.io/daemondisco/tumbleweed-osc-box:<branch> osc-box --update`,
then run `osc-box` with the same variable.

## Notes

**Why sudo and `--privileged`:** `osc build` creates the build VM's disk by
attaching an image file as a loop device and mounting it, which needs real root.
Rootless podman fails with "failed to set up loop device" even with `/dev/kvm`
passed through. The package build itself still runs inside the KVM VM.

**SSH keys for osc:** osc supports SSH-signature login (`sshkey` in oscrc), but
api.opensuse.org only offers Basic authentication, so use a password there. The
tokens on the OBS profile page are for automated actions (e.g. triggering
rebuilds), not osc logins.

## Appendix: ssh-agent as a systemd user service

If `echo $SSH_AUTH_SOCK` is empty (common under standalone window managers such
as sway), one option is a user service. See also
[ssh-agent(1)](https://man.openbsd.org/ssh-agent) and the openSUSE Security Guide's
[OpenSSH chapter](https://doc.opensuse.org/documentation/leap/security/html/book-security/cha-ssh.html).

<details>
<summary><code>~/.config/systemd/user/ssh-agent.service</code></summary>

```ini
[Unit]
Description=SSH key agent

[Service]
Type=simple
Environment=SSH_AUTH_SOCK=%t/ssh-agent.socket
ExecStart=/usr/bin/ssh-agent -D -a $SSH_AUTH_SOCK

[Install]
WantedBy=default.target
```

```sh
systemctl --user enable --now ssh-agent
# bash/zsh: export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket"
# fish:     set -Ux SSH_AUTH_SOCK $XDG_RUNTIME_DIR/ssh-agent.socket
```

Adding `AddKeysToAgent yes` to the host's entry in `~/.ssh/config` loads the key
on first use.

</details>
