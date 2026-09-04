#!/usr/bin/env bash
# provisioning/bootstrap.sh
#
# Installs Docker CE + the compose plugin on the Rocky Linux guest, and adds
# the vagrant user to the docker group. Idempotent — safe to re-run on every
# `vagrant up`/`reload` (guarded with `command -v docker`, matching Meza's
# inline-shell-provisioner style).

set -euo pipefail

if ! command -v docker &>/dev/null; then
  echo "==> Installing Docker CE"
  dnf -y install dnf-plugins-core
  dnf config-manager --add-repo https://download.docker.com/linux/rhel/docker-ce.repo
  dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
else
  echo "==> Docker already installed, skipping install"
fi

echo "==> Enabling and starting docker"
systemctl enable --now docker

if ! id -nG vagrant | grep -qw docker; then
  echo "==> Adding vagrant user to docker group"
  usermod -aG docker vagrant
fi
