# Enterprise IAM Lab — Active Directory (`corp.lab`)

Laboratório prático de **Identity and Access Management (IAM)** simulando um ambiente corporativo on-premises com Windows Server 2025, Active Directory Domain Services (AD DS), governança de acessos (**AGDLP**), delegação de menor privilégio e auditoria de eventos de segurança.

## Arquitetura do Ambiente

| Host / VM    | Função                                    | Sistema Operacional               | Rede Corporativa (`iam-corp-net`) |
| ------------ | ----------------------------------------- | --------------------------------- | --------------------------------- |
| **DC01**     | Domain Controller + DNS (`corp.lab`)      | Windows Server 2025 Standard Eval | `10.10.10.10/24`                  |
| **CLIENT01** | Estação de trabalho ingressada no domínio | Windows 11 Enterprise Eval        | `10.10.10.20/24`                  |

- **Provisionamento e Automação:** VirtualBox + Vagrant + WinRM restrito a `127.0.0.1` (sem exposição à internet e sem senhas em código).
- **Higiene de DNS:** Servidor DNS do `DC01` configurado para escutar e registrar exclusivamente na interface corporativa (`10.10.10.10`), eliminando risco de resolução multi-homed.

## O que foi implementado (Projeto 1)

- **Estrutura de OUs:** Hierarquia corporativa em `OU=Corp,DC=corp,DC=lab` separando `Users` (`Financeiro`, `TI`), `Computers` (`Workstations`), `Groups` (`Global`, `DomainLocal`) e `Privileged`.
- **Modelo AGDLP:** Controle de acesso baseado em função para compartilhamento NTFS (`C:\Shares\Financeiro`) usando grupos Global (`GG_Financeiro`) aninhados em Domain Local (`DL_Pasta_Financeiro_RW`).
- **Delegação de Menor Privilégio:** Permissão de `Reset Password` delegada ao grupo `GG_HelpDesk` (`samwise.gamgee`) apenas sobre `OU=Users`, validada com teste positivo (`frodo.baggins`) e teste negativo (`Administrator` → `Access is denied`).
- **Política de Bloqueio e Auditoria:** `Account Lockout Policy` (`LockoutThreshold=5`, `LockoutDuration=15m`, `LockoutObservationWindow=15m`) validada com simulação de bloqueio, análise dos Event IDs `4625`, `4740`, `4768` e `4769` no log `Security` e desbloqueio via PowerShell (`Unlock-ADAccount`).

## Documentação Técnica

- [Arquitetura do Laboratório](docs/architecture.md)
- [Configuração Segura do WinRM e Vagrant](docs/winrm-setup.md)
- [Deploy do Active Directory e Ingresso de Estação](docs/ad-deployment.md)
- [Estrutura de OUs, AGDLP, Delegação e Auditoria](docs/ou-agdlp-delegation.md)

## Scripts

- [`scripts/demo-winrm.ps1`](scripts/demo-winrm.ps1) — Validação inicial de conectividade remota via WinRM.
