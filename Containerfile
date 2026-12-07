# osc-box: openSUSE packaging toolbox (osc + KVM builds)
# Built and run by the osc-box script; see README.md.
FROM registry.opensuse.org/opensuse/tumbleweed:latest

# osc             - OBS client
# build           - the build scripts osc build uses (not pulled in with --no-recommends)
# obs-service-*   - source services (obs_scm, tar, recompress, cargo_vendor/cargo_audit)
# qemu-x86        - VM for --vm-type=kvm
# e2fsprogs       - mkfs.ext4 for the build VM disk image
# git, git-lfs    - src.opensuse.org package repos (tarballs are in LFS)
# openssh-clients - git over SSH, using the host's ssh-agent
# vim-small       - editing specs and changelogs (the image has no vim)
# less            - pager for osc/git output
RUN printf '%%_excludedocs 1\n' > /etc/rpm/macros.excludedocs \
    && printf "%%_install_langs C:en\n" > /etc/rpm/macros.lang \
    && zypper -n ref \
    && zypper -n in --no-recommends \
       obs-service-cargo \
       obs-service-tar \
       obs-service-obs_scm \
       obs-service-recompress \
       osc \
       build \
       qemu-x86 \
       e2fsprogs \
       git \
       git-lfs \
       openssh-clients \
       vim-small \
       less \
    && zypper -n cc -a

# LFS hooks for every repo; trust repos in /work even though the
# host user (not root) owns them
RUN git lfs install --system \
    && git config --system --add safe.directory '*'

COPY --chmod=755 kvm-build /usr/local/bin/kvm-build

WORKDIR /work
CMD ["bash", "-l"]

