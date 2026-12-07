# osc-box: openSUSE packaging toolbox (osc + KVM builds)
# Built and run by the osc-box script; see README.md.
FROM registry.opensuse.org/opensuse/tumbleweed:latest
 
# osc        - OBS client
# build      - the build scripts osc build uses (not pulled in with --no-recommends)
# qemu-kvm   - VM for --vm-type=kvm
# e2fsprogs  - mkfs.ext4 for the build VM disk image
# git, git-lfs - src.opensuse.org package repos (tarballs are in LFS)
# openssh-clients - git over SSH, using the host's ssh-agent
# neovim     - editing specs and changelogs (the image has no vim)
# less       - pager for osc/git output
RUN mkdir -p /etc/zypp/zypp.conf.d /etc/rpm \
    && printf "[main]\nrpm.install.excludedocs = yes\n" > /etc/zypp/zypp.conf.d/99-excludedocs.conf \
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
 
