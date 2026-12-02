Vagrant.configure("2") do |config|

  config.vm.box = "iam/windows-server-2025-base"
  config.vm.hostname = "DC01"
  config.vm.communicator = "winrm"

  # Rede corporativa isolada (Internal Network no VirtualBox)
  config.vm.network "private_network", ip: "10.10.10.10", virtualbox__intnet: "iam-corp-net"

  # WinRM authentication
  config.winrm.username = "Administrator"
  config.winrm.password = ENV["IAM_WINRM_PASSWORD"]
  config.winrm.transport = :negotiate
  config.winrm.basic_auth_only = false
  config.winrm.guest_port = 5985

  # VirtualBox provider
  config.vm.provider "virtualbox" do |vb|
    vb.name = "IAM-DC01"
    vb.memory = 4096
    vb.cpus = 2
  end

end
