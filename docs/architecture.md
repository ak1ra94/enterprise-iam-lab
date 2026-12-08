# Arquitetura do Laboratório — Enterprise IAM Lab (`corp.lab`)

Este documento descreve a topologia de rede, o inventário de máquinas virtuais, a camada de identidade do domínio **`corp.lab`** e os controles de segurança aplicados ao laboratório prático de **Identity and Access Management (IAM)**.

---

## 1. Visão Geral da Topologia

O ambiente simula uma infraestrutura corporativa on-premises isolada no **VirtualBox (`7.2.22`)**, com provisionamento automatizado do servidor via **Vagrant (`2.4.9`)** e estação cliente dedicada para testes de autenticação, autorização e auditoria.

A arquitetura separa explicitamente o plano de gerenciamento do host do tráfego corporativo de identidade:

- **Rede de Gerenciamento (NAT — `Ethernet` no `DC01`):** usada exclusivamente pelo Vagrant/WinRM com _port forwarding_ restrito ao loopback do host (`127.0.0.1:55985` para `5985`), sem expor o controlador de domínio à rede local ou à internet.
- **Rede Corporativa Isolada (`iam-corp-net` — `10.10.10.0/24`):** rede interna do VirtualBox sem modo _Bridge_, dedicada ao tráfego de Active Directory (LDAP, Kerberos, DNS, SMB e GPOs) entre o `DC01` e as estações de trabalho.

---

## 2. Inventário de Máquinas Virtuais e Rede

| VM (VirtualBox)   | Hostname   | Sistema Operacional                               | Recursos                        | Interfaces e Endereçamento IPv4                                                                              | DNS Client                              | Domínio / Papel Atual                                                             | Snapshot Baseline             |
| ----------------- | ---------- | ------------------------------------------------- | ------------------------------- | ------------------------------------------------------------------------------------------------------------ | --------------------------------------- | --------------------------------------------------------------------------------- | ----------------------------- |
| `IAM-WS2025-BASE` | —          | Windows Server 2025 Standard Eval (build `26100`) | 2 vCPU / 4 GB RAM               | NAT (desligada)                                                                                              | —                                       | VM-base Sysprep empacotada como box `iam/windows-server-2025-base` (**imutável**) | `pre-packaging-clean`         |
| `IAM-DC01`        | `DC01`     | Windows Server 2025 Standard Eval (build `26100`) | 2 vCPU / 4 GB RAM               | `Ethernet`: NAT (`127.0.0.1:55985 -> 5985` WinRM); `Ethernet 2`: `iam-corp-net` (`10.10.10.10/24`, `Manual`) | `127.0.0.1` (`Ethernet` e `Ethernet 2`) | **`corp.lab` (`CORP`)** — Primeiro Domain Controller com AD DS e DNS integrado    | `post-dcpromo-clean` (a frio) |
| `IAM-CLIENT01`    | `CLIENT01` | Windows 11 Enterprise Eval 64-bit (`en-us`)       | 2 vCPU / 4 GB RAM / 50 GB (EFI) | `Ethernet`: `iam-corp-net` (`10.10.10.20/24`, `Manual`)                                                      | `10.10.10.10`                           | `WORKGROUP` — Estação de trabalho pronta para ingresso em `corp.lab`              | `clean-pre-domain`            |

### Conectividade Validada na Rede Interna

- Comunicação confirmada entre `CLIENT01` (`10.10.10.20`) e `DC01` (`10.10.10.10`) dentro da rede isolada `iam-corp-net` (`Test-NetConnection -ComputerName 10.10.10.10 -Port 5985` retornando `TcpTestSucceeded: True`).

---

## 3. Camada de Identidade e DNS Integrado (`corp.lab`)

Com a promoção do `DC01` (documentada passo a passo em [`docs/ad-deployment.md`](ad-deployment.md)), a rede interna passou a operar com serviços centrais de diretório, autenticação Kerberos e resolução interna de nomes.

### Identidade do Domínio

- **Floresta e Domínio Raiz (FQDN):** `corp.lab`
- **Nome NetBIOS:** `CORP`
- **Conta Administrativa Inicial:** `CORP\Administrator`
- **Roles e Ferramentas Instaladas no `DC01`:** `AD-Domain-Services`, `RSAT-AD-PowerShell`, `GPMC` e `DNS`

### Serviços Críticos Validados (`Running` / `Automatic`)

| Serviço    | Função na Arquitetura IAM                                                                             |
| ---------- | ----------------------------------------------------------------------------------------------------- |
| `NTDS`     | Motor do banco de dados do Active Directory (`NTDS.dit`) e atendimento a consultas LDAP.              |
| `kdc`      | _Key Distribution Center_ — emissão de tickets Kerberos (`TGT` e `TGS`) para autenticação no domínio. |
| `Netlogon` | Canal seguro de autenticação de máquinas/usuários e registro dinâmico dos registros SRV no DNS.       |
| `DNS`      | Servidor DNS interno autoritativo para a zona `corp.lab` integrada ao Active Directory.               |

### Zona DNS e Descoberta de Controlador (`DC Locator`)

- **Zona Primária:** `corp.lab` (`ZoneType: Primary`, `IsDsIntegrated: True`).
- **Registros SRV Validados:**
  - `_ldap._tcp.dc._msdcs.corp.lab` -> `dc01.corp.lab` (porta `389`)
  - `_kerberos._tcp.dc._msdcs.corp.lab` -> `dc01.corp.lab` (porta `88`)

### Fluxo de Descoberta e Autenticação (`CLIENT01` para `DC01`)

1. O `CLIENT01` (`10.10.10.20`) envia consultas DNS exclusivamente ao `DC01` (`10.10.10.10`), sem depender de servidores DNS públicos que não conhecem a zona interna `corp.lab`.
2. Durante o ingresso no domínio ou logon de usuário, o mecanismo **DC Locator** consulta os registros SRV `_ldap` e `_kerberos` sob `_msdcs.corp.lab`.
3. O DNS interno retorna o destino `dc01.corp.lab` e resolve o registro `A` para `10.10.10.10`.
4. O cliente estabelece comunicação LDAP (`389`) e Kerberos (`88`) diretamente com o `DC01` dentro da rede `iam-corp-net`.

---

## 4. Controles de Segurança e Higiene Operacional

- **Isolamento de superfície:** nenhum adaptador em modo _Bridge_; a rede `iam-corp-net` isola todo o tráfego de domínio e o WinRM fica restrito ao loopback `127.0.0.1` com autenticação `:negotiate` (detalhes em [`docs/winrm-setup.md`](winrm-setup.md)).
- **Prevenção de conflito de SID:** a box `iam/windows-server-2025-base` foi preparada com **Sysprep** antes do empacotamento, preservando a `IAM-WS2025-BASE` intacta sob o snapshot `pre-packaging-clean`.
- **Higiene de segredos:** credenciais WinRM são carregadas apenas em memória via variável de sessão (`IAM_WINRM_PASSWORD`) e removidas ao encerrar o laboratório; a senha **DSRM (_Directory Services Restore Mode_)** foi inserida apenas interativamente no console do `DC01` e nunca é registrada em arquivos ou código.
- **Snapshots a frio em Domain Controller:** o snapshot `post-dcpromo-clean` da `IAM-DC01` foi criado somente com a VM desligada de forma controlada (`vagrant halt`), mitigando o risco de dessincronização do banco `NTDS.dit` (_USN rollback_).
- **Proteção no controle de versão:** `.gitignore` bloqueia `.vagrant/`, imagens `.box`, discos virtuais, logs locais e possíveis arquivos de segredos.

---

## 5. Evolução Planejada da Arquitetura

- **M2 (Próxima etapa):** ingresso do `CLIENT01` em `corp.lab`, transição do perfil de firewall para `Domain`, criação da estrutura de **OUs**, delegação de menor privilégio para Help Desk, grupos **AGDLP**, GPOs e auditoria de tickets Kerberos (`klist`) e eventos (`4624`, `4625`, `4768`, `4769`, `4740`).
- **M3:** automação do ciclo de vida **JML (Joiner, Mover, Leaver)** e relatórios de auditoria via PowerShell contra o `DC01`.
- **M4:** extensão conceitual e prática para arquitetura híbrida com **Microsoft Entra ID** (MFA, Conditional Access, PIM e governança cloud).

---

## 6. Documentos Relacionados

- [`README.md`](../README.md) — Visão geral do repositório, status do Projeto 1 e roadmap.
- [`docs/winrm-setup.md`](winrm-setup.md) — Configuração segura de WinRM e gerenciamento via Vagrant.
- [`docs/ad-deployment.md`](ad-deployment.md) — Registro completo da instalação do AD DS via DISM, promoção do `DC01`, validação SRV e troubleshooting real.
- [`scripts/demo-winrm.ps1`](../scripts/demo-winrm.ps1) — Script de validação remota via Vagrant/WinRM.
