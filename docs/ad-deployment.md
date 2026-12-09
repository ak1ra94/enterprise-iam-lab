# Active Directory Deployment & Workstation Join (`corp.lab`)

Documentação técnica da implantação do primeiro Domain Controller (`DC01`), ingresso da estação Windows 11 (`CLIENT01`), provisionamento inicial de identidade e validação de autenticação Kerberos/Auditoria no laboratório `enterprise-iam-lab`.

## 1. Arquitetura do Domínio

- **Floresta / Domínio:** `corp.lab` (NetBIOS: `CORP`)
- **Domain Controller (`DC01`):** Windows Server 2025 Standard Evaluation | IP Interno: `10.10.10.10/24` | Roles: AD DS + DNS integrado ao AD
- **Estação de Trabalho (`CLIENT01`):** Windows 11 Enterprise Evaluation | IP Interno: `10.10.10.20/24` | DNS: `10.10.10.10`
- **Rede Interna:** `iam-corp-net` (isolada da internet; WinRM restrito a `127.0.0.1:55985`)

## 2. Promoção do `DC01` e Validação Pós-Promoção

Após a instalação da role `AD-Domain-Services` (via DISM) e promoção da floresta `corp.lab` com `Install-ADDSForest`, foram validados os pilares críticos do Domain Controller:

- **Serviços críticos (`Running` / `Automatic`):** `NTDS`, `DNS`, `Netlogon` e `kdc`.
- **Zona DNS:** `corp.lab` (`Primary`, `IsDsIntegrated : True`).
- **Registros SRV:** `_ldap._tcp.dc._msdcs.corp.lab` (`dc01.corp.lab:389`) e `_kerberos._tcp.dc._msdcs.corp.lab` (`dc01.corp.lab:88`).
- **Proteção:** Snapshot a frio `post-dcpromo-clean` criado na `IAM-DC01`.

## 3. Ingresso do `CLIENT01` e Troubleshooting

### Troubleshooting de Boot UEFI (`DXE_AP`)
Durante a inicialização da VM `IAM-CLIENT01` no VirtualBox 7.2 sob VBS/HVCI, o boot travou em tela preta ainda no firmware UEFI (`VBox.log`: `EFI: debug point DXE_AP` após `PciHostBridgeDxe.efi`).
- **Causa raiz:** Conflito de inicialização do segundo processador virtual (Application Processor) no firmware UEFI sob VBS/HVCI.
- **Resolução:** Renovação do arquivo `.nvram`, desativação de dispositivos PCI não essenciais (Áudio/USB 3.0) e ajuste para 1 vCPU (`VBoxManage modifyvm "IAM-CLIENT01" --cpus 1`), restabelecendo o boot do Windows 11.

### Validação de DNS, Ingresso e Canal Seguro
1. Validada resolução de `corp.lab` e registros SRV `_ldap` e `_kerberos` a partir do `CLIENT01` apontando para `10.10.10.10`.
2. Ingresso executado via PowerShell: `Add-Computer -DomainName "corp.lab" -Credential (Get-Credential) -Restart`.
3. Validações pós-ingresso:
   - `Get-NetConnectionProfile`: perfil de rede alterado automaticamente para **`DomainAuthenticated`**.
   - `nltest /sc_verify:corp.lab`: canal seguro validado com `\\DC01.corp.lab` (`Authentication Service: Kerberos`, `0x0 NERR_Success`).
   - `Get-ADComputer -Identity CLIENT01`: objeto criado e habilitado em `CN=Computers,DC=corp,DC=lab`.
   - Snapshot a frio `post-domain-join-clean` criado na `IAM-CLIENT01`.

## 4. Provisionamento Inicial, Kerberos e Auditoria

- **Provisionamento via PowerShell (`New-ADUser`):** criada conta padrão `frodo.baggins@corp.lab` (Departamento: Financeiro | Cargo: Analista Financeiro | `Enabled : True`), seguindo o princípio do menor privilégio.
- **Validação Kerberos no `CLIENT01`:** logon realizado como `corp\frodo.baggins` e ticket **TGT** (`krbtgt/CORP.LAB`) confirmado via `klist`.
- **Auditoria no `DC01`:** eventos de logon **`4624`** confirmados no log `Security` via `Get-WinEvent`.