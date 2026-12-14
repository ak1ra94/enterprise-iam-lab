# -*- mode: ruby -*-
# vi: set ft=ruby :
#
# Enterprise IAM Lab - Domain Controller (DC01 / corp.lab)
# Provisioned on Windows Server 2025 via VirtualBox + WinRM (loopback-only forward).

skip_secret_check = ARGV.include?("validate") || ARGV.include?("--help") || ARGV.include?("-h")
winrm_password = ENV["IAM_WINRM_PASSWORD"]

if !skip_secret_check && (winrm_password.nil? || winrm_password.strip.empty?)
  abort(
    "Erro: defina a variável de ambiente IAM_WINRM_PASSWORD antes de executar o Vagrant.\n" \
    "Exemplo (PowerShell): $env:IAM_WINRM_PASSWORD = 'SuaSenhaDoLab'"
  )
end

Vagrant.configure("2") do |config|
  config.vm.box = "iam/windows-server-2025-base"
  config.vm.hostname = "DC01"
  config.vm.communicator = "winrm"

  # WinRM exposed strictly on host loopback (127.0.0.1) to prevent LAN exposure
  config.vm.network "forwarded_port",
    guest: 5985,
    host: 55985,
    host_ip: "127.0.0.1",
    id: "winrm",
    auto_correct: false

  # Isolated internal lab network for Active Directory (corp.lab)
  config.vm.network "private_network",
    ip: "10.10.10.10",
    virtualbox__intnet: "iam-corp-net"

  config.winrm.username = "Administrator"
  config.winrm.password = winrm_password.to_s
  config.winrm.transport = :negotiate
  config.winrm.basic_auth_only = false
  config.winrm.guest_port = 5985

  config.vm.provider "virtualbox" do |vb|
    vb.name = "IAM-DC01"
    vb.memory = 4096
    vb.cpus = 2
  end
end
