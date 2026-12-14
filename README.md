# Enterprise IAM Lab — Active Directory, AGDLP & Governança On-Premises

![Windows Server 2025](https://img.shields.io/badge/Windows%20Server-2025-0078D6?style=flat-square&logo=windows&logoColor=white)
![Active Directory](https://img.shields.io/badge/Active%20Directory-AD%20DS%20%7C%20DNS-005A9E?style=flat-square)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square&logo=powershell&logoColor=white)
![AGDLP & RBAC](https://img.shields.io/badge/Model-AGDLP%20%26%20RBAC-2E7D32?style=flat-square)
![Projeto 1: Concluído](https://img.shields.io/badge/Projeto%201-Conclu%C3%ADdo-1B8A5A?style=flat-square)
![License: MIT](https://img.shields.io/badge/License-MIT-F4B400?style=flat-square)

Laboratório prático de **Identity & Access Management (IAM)** on-premises desenvolvido para simular controles corporativos de identidade, autorização baseada em papéis (**AGDLP / RBAC**), delegação de menor privilégio, políticas de bloqueio de conta (**Account Lockout Policy**), auditoria de eventos de segurança do Windows e endurecimento de rede/DNS em um ambiente reproduzível com **Vagrant** e **VirtualBox**.

---

## Visão Geral do Projeto

O repositório documenta a construção e a validação operacional do domínio **`corp.lab`**, estruturado com foco em segurança defensiva, rastreabilidade e reprodutibilidade:

- **Infraestrutura isolada e reproduzível:** provisionamento com Vagrant/VirtualBox, rede interna isolada e gestão de segredos em tempo de execução.
- **Governança de identidade no AD DS:** hierarquia segmentada de OUs com isolamento de contas privilegiadas e controle de acesso via modelo **AGDLP**.
- **Menor privilégio comprovado:** delegação granular de redefinição de senha validada com testes positivos e negativos.
- **Detecção e resposta a incidentes de autenticação:** política de bloqueio configurada e correlacionada com Event IDs do Security Log.

---

## Arquitetura do Ambiente

### Topologia de Rede e Gestão

```mermaid
flowchart LR
    HOST["Host Windows 11 (Vagrant + VirtualBox 7.2+)"]
    WINRM["WinRM Loopback (127.0.0.1:55985 -> 5985 / :negotiate)"]

    subgraph NET["Rede Isolada iam-corp-net (10.10.10.0/24)"]
        DC01["DC01 - 10.10.10.10/24 (Windows Server 2025 / AD DS + DNS corp.lab)"]
        CLIENT01["CLIENT01 - 10.10.10.20/24 (Windows 11 / Domain-Joined corp.lab)"]
        DC01 <--> CLIENT01
    end

    HOST --> WINRM
    WINRM --> DC01
```

### Inventário de Máquinas Virtuais

| VM | Sistema Operacional | IP (`iam-corp-net`) | Função no Laboratório | Snapshot de Referência | Observações Técnicas |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`DC01`** | Windows Server 2025 | `10.10.10.10/24` | Domain Controller (`AD DS` + `DNS` para `corp.lab`) | `post-dcpromo-clean` (cold snapshot) | Gerenciado via WinRM loopback (`127.0.0.1:55985 -> 5985`) |
| **`CLIENT01`** | Windows 11 | `10.10.10.20/24` | Estação de trabalho ingressada em `corp.lab` | `post-domain-join-clean` | Configurada com `1 vCPU` (mitigação de boot UEFI `DXE_AP`) |

### Destaques de Segurança e Hardening

- **Segmentação de rede (`iam-corp-net`):** comunicação corporativa restrita à sub-rede interna `10.10.10.0/24`, sem exposição direta de serviços do domínio à LAN externa.
- **WinRM restrito ao loopback:** acesso administrativo do host ao `DC01` mapeado apenas em `127.0.0.1:55985 -> 5985` utilizando transporte autenticado `:negotiate`.
- **Higiene de credenciais em runtime:** a senha de acesso WinRM é injetada exclusivamente via variável de ambiente `IAM_WINRM_PASSWORD` durante a sessão, sem senhas hardcoded no repositório.
- **DNS single-homed:** o serviço DNS no `DC01` foi configurado para escutar exclusivamente na interface corporativa `10.10.10.10`, evitando registro indevido de interfaces NAT/administrativas.
- **Integridade do AD DS com cold snapshots:** snapshots do `DC01` (`post-dcpromo-clean`) são capturados com a VM desligada para prevenir inconsistências de replicação e **USN rollback**.

---

## O que foi implementado (Projeto 1 — Concluído)

Todas as entregas abaixo foram implementadas e validadas no ambiente `corp.lab`:

### 1. Estrutura de Unidades Organizacionais (OUs)

Foram criadas **10 OUs** sob a raiz administrativa `OU=Corp,DC=corp,DC=lab`, separando usuários, estações de trabalho, grupos e identidades privilegiadas:

- `OU=Corp,DC=corp,DC=lab`
  - `Users` (`Users/Financeiro`, `Users/TI`)
  - `Computers` (`Computers/Workstations`)
  - `Groups` (`Groups/Global`, `Groups/DomainLocal`)
  - `Privileged` *(isolada das delegações operacionais de suporte)*

### 2. Controle de Acesso com Modelo AGDLP

Implementação do padrão **Account -> Global Group -> Domain Local Group -> Permission** para desacoplar papéis organizacionais de ACLs de recursos:

```mermaid
flowchart LR
    A["Account: frodo.baggins"] --> G["Global Group: GG_Financeiro"]
    G --> DL["Domain Local Group: DL_Pasta_Financeiro_RW"]
    DL --> P["Permission: NTFS C:\Shares\Financeiro"]
```

### 3. Delegação de Menor Privilégio

- Permissão granular de **`Reset Password`** delegada ao grupo **`GG_HelpDesk`** (membro: `samwise.gamgee`) exclusivamente sobre **`OU=Users`**.
- **Teste positivo validado:** redefinição de senha executada com sucesso para o usuário padrão `frodo.baggins`.
- **Teste negativo validado:** tentativa de alteração contra a conta privilegiada `Administrator` bloqueada com **`Access is denied`**, comprovando o isolamento de **`OU=Privileged`** e a aderência ao princípio do menor privilégio.

### 4. Account Lockout Policy & Auditoria de Segurança

- Política configurada no domínio com os parâmetros:
  - `LockoutThreshold = 5` tentativas inválidas
  - `LockoutDuration = 15m`
  - `LockoutObservationWindow = 15m`
- Validação prática do disparo de bloqueio de conta, correlação de eventos no Security Log do `DC01` para os **Event IDs `4624`, `4625`, `4740`, `4768` e `4769`**, e desbloqueio operacional documentado via cmdlet `Unlock-ADAccount`.

### 5. Troubleshooting Real de Virtualização

- Diagnóstico e resolução de falha de inicialização UEFI (**`DXE_AP`**) na VM **`CLIENT01`** executando sob **VirtualBox 7.2** em host Windows 11 com **VBS/HVCI** habilitado, estabilizada mediante ajuste de topologia para **`1 vCPU`** antes do ingresso no domínio `corp.lab`.

---

## Como Reproduzir (Pré-requisitos & Execução)

### Pré-requisitos

- **VirtualBox 7.2+**
- **Vagrant 2.4+**
- **PowerShell 5.1+**
- Base box local previamente preparada com Sysprep: **`iam/windows-server-2025-base`**

### Provisionamento e Teste de Conectividade WinRM (Host)

Execute os comandos abaixo a partir da raiz do repositório no host Windows:

```powershell
# 1. Defina a senha de laboratório apenas na sessão atual (não salve em arquivos)
$env:IAM_WINRM_PASSWORD = "<DEFINA_A_SENHA_DE_LAB_AQUI>"

# 2. Suba o ambiente definido no Vagrantfile
vagrant up

# 3. Valide a conectividade WinRM via loopback (127.0.0.1:55985)
.\scripts\demo-winrm.ps1

# 4. Limpe a variável de ambiente ao encerrar a sessão
Remove-Item Env:IAM_WINRM_PASSWORD
```

### Scripts de Automação e Auditoria (Execução no `DC01`)

> **Nota de Escopo:** Os scripts `scripts/setup-ou-agdlp.ps1`, `scripts/audit-ad-security.ps1` e `scripts/verify-domain-health.ps1` são **scripts reutilizáveis de automação e referência** projetados para execução direta no **`DC01`** (com módulo `ActiveDirectory` disponível). Operações que realizam alterações no diretório suportam o parâmetro **`-WhatIf`** para simulação segura antes da aplicação.

---

## Documentação Técnica & Scripts

### Documentação (`docs/`)

| Documento | Descrição |
| :--- | :--- |
| [`docs/architecture.md`](docs/architecture.md) | Arquitetura de rede (`iam-corp-net`), inventário das VMs, hardening de DNS e estratégia de snapshots. |
| [`docs/winrm-setup.md`](docs/winrm-setup.md) | Configuração de WinRM via loopback (`127.0.0.1:55985 -> 5985`), autenticação `:negotiate` e gestão de `IAM_WINRM_PASSWORD`. |
| [`docs/ad-deployment.md`](docs/ad-deployment.md) | Promoção do `DC01`, configuração de AD DS/DNS (`corp.lab`), ingresso do `CLIENT01` e resolução do erro UEFI `DXE_AP`. |
| [`docs/ou-agdlp-delegation.md`](docs/ou-agdlp-delegation.md) | Estrutura de 10 OUs, implementação AGDLP, delegação de `Reset Password`, testes positivo/negativo e auditoria de bloqueio. |

### Scripts PowerShell (`scripts/`)

| Script | Ambiente Alvo | Finalidade |
| :--- | :--- | :--- |
| [`scripts/demo-winrm.ps1`](scripts/demo-winrm.ps1) | Host Windows | Valida a sessão WinRM loopback contra o `DC01` com credenciais fornecidas interativamente (`Get-Credential`). |
| [`scripts/verify-domain-health.ps1`](scripts/verify-domain-health.ps1) | `DC01` (Referência) | Verifica saúde de serviços críticos de AD DS, DNS e parâmetros essenciais do domínio `corp.lab`. |
| [`scripts/setup-ou-agdlp.ps1`](scripts/setup-ou-agdlp.ps1) | `DC01` (Referência) | Script idempotente (com suporte a `-WhatIf`) para estruturar OUs, grupos AGDLP e recursos de laboratório. |
| [`scripts/audit-ad-security.ps1`](scripts/audit-ad-security.ps1) | `DC01` (Referência) | Coleta e inspeciona eventos de autenticação/bloqueio (`4624`, `4625`, `4740`, `4768`, `4769`) e estado de contas. |

---

## Roadmap do Laboratório (M0–M4)

| Módulo | Escopo | Status |
| :--- | :--- | :--- |
| **M0** | Infraestrutura Base (VirtualBox, Vagrant, Base Box Sysprep e Rede Isolada) | **Concluído** |
| **M1** | Fundamentos IAM e Ciclo de Vida de Identidades (JML — Joiner, Mover, Leaver) | **Concluído** |
| **M2** | Active Directory, AGDLP, Delegação de Menor Privilégio e Auditoria (`corp.lab`) | **Concluído (Projeto 1)** |
| **M3** | Automação IAM com PowerShell (Ciclo JML Automatizado & Relatórios) | **Próximo / Planejado** |
| **M4** | Identidade Híbrida e Microsoft Entra ID | **Planejado** |

---

## Aviso Ético e Licença

> **Uso Ético e Educacional:** Este repositório destina-se exclusivamente a estudos defensivos, engenharia de IAM e administração segura de identidades em ambientes virtuais isolados e controlados. Nenhuma credencial real, dado sensível ou infraestrutura de produção é utilizada ou exposta neste projeto.

Distribuído sob a licença **MIT**. Consulte o arquivo [`LICENSE`](LICENSE) para mais informações.
