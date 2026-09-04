# -*- mode: ruby -*-
# vi: set ft=ruby :
require 'yaml'

# Sandbox VM for the local-ai stack.
#
# Ollama stays dockerized on the host (GPU passthrough); everything else
# (open-webui, open-terminal, mediawiki-mcp, filesystem-mcp) runs inside this
# VM via vm/docker-compose.yml, so an untrusted agentic tool never gets direct
# access to the host filesystem or Docker socket.
#
# If you'd like to customize the configuration of this VM without editing this
# file, copy vagrantconf.default.yml to vagrantconf.yml and edit that instead
# (same convention as ~/src/meza). vagrantconf.yml is gitignored.
#
# For deeper Ruby-level overrides, create a 'Vagrantfile-extra.rb' in this
# folder — it is loaded automatically at the end of this file and is
# gitignored (pattern from mediawiki-vagrant).

Vagrant.require_version '>= 2.2.0'

# Detect host OS early (before plugin checks) so we can select the right
# provider. Source: https://stackoverflow.com/questions/26811089
module OS
  def OS.windows?
    (/cygwin|mswin|mingw|bccwin|wince|emx/ =~ RUBY_PLATFORM) != nil
  end

  def OS.mac?
    (/darwin/ =~ RUBY_PLATFORM) != nil
  end

  def OS.unix?
    !OS.windows?
  end

  def OS.linux?
    OS.unix? and not OS.mac?
  end
end

# On Linux, default to libvirt to avoid the KVM/VirtualBox hypervisor conflict
# with Docker (which also uses KVM). On Mac/Windows, default to VirtualBox.
# Override with: VAGRANT_DEFAULT_PROVIDER=virtualbox vagrant up
VAGRANT_PROVIDER = (ENV['VAGRANT_DEFAULT_PROVIDER'] || (OS.linux? ? 'libvirt' : 'virtualbox'))
ENV['VAGRANT_DEFAULT_PROVIDER'] = VAGRANT_PROVIDER
USING_LIBVIRT = (VAGRANT_PROVIDER == 'libvirt')

if ARGV[0] != 'plugin' && ARGV[0] != 'destroy'
  required_plugins = USING_LIBVIRT ? ['vagrant-libvirt'] : ['vagrant-vbguest']
  plugins_to_install = required_plugins.select { |plugin| not Vagrant.has_plugin? plugin }
  if not plugins_to_install.empty?
    puts "Installing plugins: #{plugins_to_install.join(' ')}"
    if system "vagrant plugin install --local #{plugins_to_install.join(' ')}"
      exec "vagrant #{ARGV.join(' ')}"
    else
      abort "Installation of one or more plugins has failed. Aborting."
    end
  end
end

if File.file?("#{File.dirname(__FILE__)}/vagrantconf.yml")
  configuration = YAML::load(File.read("#{File.dirname(__FILE__)}/vagrantconf.yml"))
else
  configuration = YAML::load(File.read("#{File.dirname(__FILE__)}/vagrantconf.default.yml"))
end

install_directory = configuration.key?("install_directory") ? configuration["install_directory"] : "/opt"

if configuration.key?("baseBox")
  baseBox = configuration["baseBox"]
elsif configuration["box_os"] == "debian"
  baseBox = "debian/contrib-stretch64"
else
  # default / "rockylinux" — generic/rocky8 has better VirtualBox compatibility
  baseBox = "generic/rocky8"
end

static_ip = configuration["static_ip"]
vagrant_ram = configuration["vagrant_ram"]
vagrant_cores = configuration["vagrant_cores"]
open_webui_host_port = configuration["open_webui_host_port"] || 8080

Vagrant.configure("2") do |config|
  config.vm.box = baseBox
  config.vm.hostname = "local-ai-vm"

  # Increase boot timeout for slower systems or first-time box downloads
  config.vm.boot_timeout = 600

  # Disable VirtualBox Guest Additions auto-update (VirtualBox provider only) —
  # Guest Additions install correctly on first boot and don't need reinstalling.
  # Guard with Vagrant.has_plugin? so this is safe even without vagrant-vbguest
  # installed (pattern from mediawiki-vagrant / meza).
  config.vbguest.auto_update = false if !USING_LIBVIRT && Vagrant.has_plugin?('vagrant-vbguest')

  config.vm.network :private_network, ip: static_ip

  # Open WebUI listens on 8080 inside its container regardless of the external
  # port; forward it to localhost for convenience (in addition to browsing
  # directly to http://#{static_ip}:8080). host_ip omitted so 192.168.56.56
  # (Meza) and other guests on the shared network can reach it too, not just
  # the physical host's loopback.
  config.vm.network :forwarded_port, guest: 8080, host: open_webui_host_port
  # open-terminal, matches today's host convention.
  config.vm.network :forwarded_port, guest: 8000, host: 8000, host_ip: "127.0.0.1"

  config.vm.provider :virtualbox do |v|
    v.memory = vagrant_ram
    v.cpus = vagrant_cores
    v.customize ["modifyvm", :id, "--natdnshostresolver1", "on"]
    v.customize ["modifyvm", :id, "--cableconnected1", "on"]
  end

  # libvirt provider (Linux default). Host prerequisites (Debian/Ubuntu):
  #   apt install libvirt-dev libvirt-daemon-system qemu-kvm
  # Host prerequisites (RHEL/Rocky/Alma): dnf install libvirt-devel qemu-kvm
  # Then: vagrant plugin install vagrant-libvirt
  config.vm.provider :libvirt do |v|
    v.memory = vagrant_ram
    v.cpus = vagrant_cores
    # Required on Fedora 30+ hosts to fix private networking (rhbz#1697773).
    # Pattern from mediawiki-vagrant / meza.
    v.qemu_use_session = false
  end

  # Disable the default synced folder at /vagrant; use install_directory instead.
  config.vm.synced_folder ".", "/vagrant", disabled: true

  if USING_LIBVIRT
    # NFS provides a persistent, bidirectional mount under libvirt — no need
    # to run `vagrant rsync-auto` in a separate terminal.
    config.vm.synced_folder ".", "#{install_directory}/local-ai",
      type: "nfs",
      nfs_udp: false
    # Gives the guest (and thus open-terminal / filesystem-mcp / mediawiki-mcp
    # inside it) access to the meza cert, the mcp config, and the general
    # repos tree.
    config.vm.synced_folder "/home/greg/src", "/home/user/repos",
      type: "nfs",
      nfs_udp: false
  else
    # VirtualBox shared folders require explicit owner/group UID/GID.
    config.vm.synced_folder ".", "#{install_directory}/local-ai", type: "virtualbox", owner: 10000, group: 10000, mount_options: ["dmode=775,fmode=755"]
    config.vm.synced_folder "/home/greg/src", "/home/user/repos", type: "virtualbox", owner: 10000, group: 10000, mount_options: ["dmode=775,fmode=755"]
  end

  config.vm.provision :shell, path: "provisioning/bootstrap.sh"

  # Run last, and every `vagrant up`/`reload`, so the guest stack is always
  # (re)started with the current compose file and .env.
  config.vm.provision :shell,
    run: "always",
    inline: "cd #{install_directory}/local-ai && docker compose -f vm/docker-compose.yml --env-file .env up -d"

  config.vm.post_up_message = <<~MSG

    local-ai sandbox VM is ready.

    Browse:
      http://localhost:#{open_webui_host_port}   (Open WebUI, forwarded port)
      http://#{static_ip}:8080                    (Open WebUI, direct)
      http://localhost:8000                       (Open Terminal, forwarded port)

    SSH in:
      vagrant ssh

    When done:
      vagrant halt     # stop the VM (data preserved)
      vagrant destroy  # remove the VM and all its data

  MSG
end

# Load custom Vagrantfile overrides from 'Vagrantfile-extra.rb', if present.
begin
  require "#{File.dirname(__FILE__)}/Vagrantfile-extra"
rescue LoadError
end
