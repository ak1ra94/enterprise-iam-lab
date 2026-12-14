# Arquitetura do Laboratório — Enterprise IAM Lab

Este documento descreve a arquitetura técnica atual e verificada do **Enterprise IAM Lab** (`corp.lab`), incluindo plataforma de virtualização, topologia de rede isolada, inventário de máquinas virtuais, serviços críticos de diretório, endurecimento de DNS, controles de segurança e roadmap de evolução.

---

## 1. Plataforma e Topologia de Rede

O ambiente executa localmente sobre **VirtualBox `7.2.22`** com orquestração e gerenciamento remoto via **Vagrant `2.4.9`** a partir de um host Windows 11. O tráfego corporativo de Active Directory permanece segregado em uma rede interna isolada (`iam-corp-net`, sub-rede `10.10.10.0/24`), enquanto o gerenciamento remoto do host para o Domain Controller utiliza exclusivamente encaminhamento NAT vinculado ao loopback (`127.0.0.1:55985 -> 5985`).

```mermaid
flowchart LR
    Host["Host Windows 11 - Vagrant 2.4.9 / VirtualBox 7.2.22"]
    DC01["IAM-DC01 (DC01) - Windows Server 2025 - AD DS + DNS corp.lab - 10.10.10.10/24"]
    Net["Rede Interna Isolada: iam-corp-net (10.10.10.0/24)"]
    Client["IAM-CLIENT01 (CLIENT01) - Windows 11 Enterprise - Ingressada em corp.lab - 10.10.10.20/24"]

    Host -->|"WinRM NAT Loopback 127.0.0.1:55985 -> 5985"| DC01
    DC01 <-->|"DNS / LDAP / Kerberos / SMB"| Net
    Net <-->|"Domain Join / Auth / GPO"| Client
```

### Segmentos de Rede

| Rede / Interface | Tipo | Endereçamento | Finalidade |
|---|---|---|---|
| `Ethernet` (`IAM-DC01`) | NAT (VirtualBox) com Port Forwarding | Loopback `127.0.0.1:55985 -> 5985` | Gerenciamento remoto WinRM restrito ao host (sem exposição na LAN) |
| `iam-corp-net` | Internal Network (VirtualBox) | `10.10.10.0/24` | Rede corporativa isolada para tráfego AD DS, DNS, Kerberos, LDAP, SMB e Domain Join |

---

## 2. Inventário de Máquinas Virtuais

| VM / Hostname | Sistema Operacional | Recursos Alocados | Rede & Endereçamento | Papel / Estado Atual | Snapshots de Referência |
|---|---|---|---|---|---|
| **`IAM-WS2025-BASE`** | Windows Server 2025 Standard Eval (build `26100`) | 2 vCPU / 4 GB RAM | NAT (build base) | Imagem base imutável pós-Sysprep empacotada como box Vagrant `iam/windows-server-2025-base` | `pre-packaging-clean` |
| **`IAM-DC01`** (`DC01`) | Windows Server 2025 Standard Eval (build `26100`) | 2 vCPU / 4 GB RAM | `Ethernet`: NAT (`127.0.0.1:55985 -> 5985`)<br>`Ethernet 2`: `iam-corp-net` (`10.10.10.10/24`) | Domain Controller da floresta/domínio `corp.lab` (`CORP`) + DNS integrado ao AD (single-homed em `10.10.10.10`) | `post-dcpromo-clean` *(cold)* |
| **`IAM-CLIENT01`** (`CLIENT01`) | Windows 11 Enterprise Eval 64-bit (`en-us`) | **1 vCPU**\* / 4 GB RAM / 50 GB EFI | `Ethernet`: `iam-corp-net` (`10.10.10.20/24`), DNS `10.10.10.10` | Estação ingressada em `corp.lab`, posicionada em `OU=Workstations,OU=Computers,OU=Corp,DC=corp,DC=lab`, perfil de rede `DomainAuthenticated` | `clean-pre-domain`, `post-domain-join-clean` |

> \* **Nota de engenharia sobre `IAM-CLIENT01`:** a alocação foi ajustada de 2 vCPU para **1 vCPU** para contornar o travamento UEFI `DXE_AP` no VirtualBox 7.2 sob VBS/HVCI. O diagnóstico detalhado e a resolução estão documentados em [`ad-deployment.md`](ad-deployment.md).

---

## 3. Identidade do Domínio e Serviços Críticos

### Parâmetros de Diretório

- **Floresta / Domínio FQDN:** `corp.lab`
- **Nome NetBIOS:** `CORP`
- **Controlador de Domínio:** `DC01.corp.lab` (`10.10.10.10`)
- **Estação Membro:** `CLIENT01.corp.lab` (`10.10.10.20`)
- **Raiz de OUs Corporativas:** `OU=Corp,DC=corp,DC=lab` (detalhada em [`ou-agdlp-delegation.md`](ou-agdlp-delegation.md))

### Serviços Críticos Monitorados no `DC01`

| Serviço | Nome do Serviço | Responsabilidade |
|---|---|---|
| Active Directory Domain Services | `NTDS` | Banco de dados do diretório, autenticação, autorização e replicação |
| Kerberos Key Distribution Center | `kdc` | Emissão de tickets TGT (`4768`) e TGS (`4769`) para autenticação no domínio |
| Netlogon | `Netlogon` | Canal seguro entre máquinas membro e DC, registro de registros SRV do DC Locator |
| DNS Server | `DNS` | Resolução de nomes da zona integrada ao AD `corp.lab` e descoberta de controladores de domínio |

---

## 4. Endurecimento de DNS (Single-Homed) e DC Locator

Como o `IAM-DC01` possui duas interfaces (`Ethernet` em NAT para WinRM e `Ethernet 2` em `iam-corp-net`), um Domain Controller *multi-homed* sem endurecimento pode registrar o endereço IP da interface NAT na zona DNS do Active Directory. Isso provoca respostas intermitentes ou inalcançáveis para estações situadas exclusivamente na rede interna `iam-corp-net`.

### Hardening Aplicado no `DC01`

- **Escuta restrita (Single-Homed DNS):** o serviço DNS escuta **exclusivamente** no endereço corporativo `10.10.10.10`.
- **Registro DNS controlado:** o registro dinâmico de IP na zona do domínio é limitado à interface interna (`10.10.10.10`), eliminando a divulgação de endereços NAT na zona `corp.lab`.
- **DC Locator íntegro:** os registros SRV críticos (`_ldap._tcp.dc._msdcs.corp.lab` e `_kerberos._tcp.dc._msdcs.corp.lab`) apontam de forma determinística para `DC01.corp.lab` (`10.10.10.10`), garantindo descoberta confiável do Domain Controller pelo `CLIENT01` e demais futuros membros.

---

## 5. Controles de Segurança e Higiene Operacional

1. **Snapshots a frio (*Cold Snapshots*):** snapshots do Domain Controller (`post-dcpromo-clean`) são capturados exclusivamente com a VM desligada, mitigando riscos de inconsistência de diretório (como *USN rollback*).
2. **DSRM exclusivamente interativo:** a senha do *Directory Services Restore Mode* (DSRM) é informada somente de forma interativa durante a promoção, nunca persistida em scripts, arquivos de configuração ou histórico Git.
3. **Higiene de credenciais e segredos:** nenhuma senha, hostname pessoal ou caminho local específico de máquina é versionado no repositório. A credencial de automação WinRM é injetada em tempo de execução via variável de ambiente (`IAM_WINRM_PASSWORD`).
4. **Isolamento de rede e superfície mínima:** `iam-corp-net` não possui roteamento para a rede local; o port forwarding WinRM é restrito ao loopback `127.0.0.1:55985`, com autenticação `:negotiate`, Basic desabilitado e `AllowUnencrypted = false` (ver [`winrm-setup.md`](winrm-setup.md)).
5. **Proteção de repositório (`.gitignore`):** artefatos transitórios de estado local (`.vagrant/`, boxes locais, logs e temporários) são explicitamente ignorados pelo controle de versão.

---

## 6. Evolução e Roadmap do Laboratório

| Marco | Escopo Principal | Status |
|---|---|---|
| **M0 — Infraestrutura Base** | Imagem base Windows Server 2025 pós-Sysprep (`iam/windows-server-2025-base`), rede isolada (`10.10.10.0/24`), WinRM via NAT loopback e integração Vagrant | **Concluído** |
| **M1 — Fundamentos IAM e Ciclo JML** | Pilares AuthN/AuthZ/Accounting, ciclo de vida Joiner/Mover/Leaver (JML), RBAC, menor privilégio e governança de acessos | **Concluído** |
| **M2 — Projeto 1: Active Directory (`corp.lab`)** | Promoção do `DC01`, DNS single-homed (`10.10.10.10`), ingresso do `CLIENT01`, 10 OUs sob `OU=Corp`, RBAC AGDLP (`C:\Shares\Financeiro`), delegação `Reset Password` para `GG_HelpDesk` (testes positivo/negativo), Account Lockout Policy e auditoria (`4624`, `4625`, `4740`, `4768`, `4769`) | **Concluído** |
| **M3 — Automação IAM de Ciclo de Vida (JML)** | Scripts PowerShell para Joiners, Movers e Leavers, provisão padronizada e relatórios de revisão de acessos | **Próximo** |
| **M4 — Identidade Híbrida (Entra ID)** | Integração híbrida com Microsoft Entra ID, sincronização de identidades e governança em nuvem | **Planejado** |

---

## Documentos e Scripts Relacionados

### Documentação
- [`../README.md`](../README.md) — Visão geral executiva do repositório
- [`winrm-setup.md`](winrm-setup.md) — Baseline M0 de gerenciamento remoto WinRM e NAT loopback
- [`ad-deployment.md`](ad-deployment.md) — Implantação do AD DS (`DC01`), DNS hardening e ingresso do `CLIENT01`
- [`ou-agdlp-delegation.md`](ou-agdlp-delegation.md) — Estrutura de 10 OUs, modelo AGDLP, delegação de Help Desk e Account Lockout

### Scripts PowerShell
- [`../scripts/demo-winrm.ps1`](../scripts/demo-winrm.ps1) — Validação de conectividade WinRM no baseline M0
- [`../scripts/verify-domain-health.ps1`](../scripts/verify-domain-health.ps1) — Verificação de saúde do domínio, serviços críticos e DNS/DC Locator
- [`../scripts/setup-ou-agdlp.ps1`](../scripts/setup-ou-agdlp.ps1) — Referência reutilizável para criação da árvore de OUs e grupos AGDLP
- [`../scripts/audit-ad-security.ps1`](../scripts/audit-ad-security.ps1) — Auditoria de política de lockout, contas bloqueadas e Event IDs de segurança (`4624`, `4625`, `4740`, `4768`, `4769`)
