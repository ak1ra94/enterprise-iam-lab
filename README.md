# Enterprise IAM Lab

Laboratório prático de **Identity and Access Management (IAM)** focado em administração de identidades, Active Directory, governança de acessos e automação com PowerShell em ambiente corporativo simulado.

## Arquitetura do Laboratório (Rede Isolada)

O ambiente opera em uma rede interna isolada (`iam-corp-net` — `10.10.10.0/24`) no VirtualBox, garantindo segmentação e segurança sem expor o controlador de domínio à internet.

| Hostname   | Sistema Operacional               | IP (`iam-corp-net`) | Função / Estado Atual                                                                                                                           | Snapshot Baseline             |
| ---------- | --------------------------------- | ------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| `DC01`     | Windows Server 2025 Standard Eval | `10.10.10.10/24`    | **Domain Controller (`corp.lab` / `CORP`) + DNS integrado** — `NTDS`, `DNS`, `Netlogon`, `kdc` e registros SRV (`_ldap`, `_kerberos`) validados | `post-dcpromo-clean` (a frio) |
| `CLIENT01` | Windows 11 Enterprise Eval        | `10.10.10.20/24`    | Estação de trabalho (`WORKGROUP`, DNS `10.10.10.10`) — pronta para ingresso em `corp.lab`                                                       | `clean-pre-domain`            |

## Decisões Técnicas e Segurança

- **Automação reproduzível:** VM `DC01` provisionada via `Vagrantfile` a partir de uma box base local (`iam/windows-server-2025-base`) preparada com Sysprep para evitar conflito de Machine SID.
- **Gerenciamento remoto seguro:** Comunicação WinRM configurada via NAT (`127.0.0.1:55985 -> 5985`) utilizando autenticação `:negotiate`, sem expor portas administrativas à rede externa.
- **Higiene de segredos:** Credenciais injetadas apenas em tempo de execução via variável de ambiente local (`IAM_WINRM_PASSWORD`), removida após o uso e nunca versionada no código.
- **Controle de versão seguro:** `.gitignore` configurado para bloquear arquivos `.vagrant/`, discos virtuais e potenciais segredos.
- **Proteção de estado:** Snapshots de recuperação criados antes de alterações críticas (`pre-packaging-clean` na VM-base e `clean-pre-domain` no `CLIENT01`).

## Validações Concluídas (Módulo 0 — Infraestrutura Base)

- [x] Empacotamento de box base Windows Server 2025 com Vagrant e VirtualBox.
- [x] Provisionamento automatizado do `DC01` via `Vagrantfile` com interface dedicada na rede interna `10.10.10.0/24`.
- [x] Configuração manual do `CLIENT01` na rede `10.10.10.0/24` com IP estático e DNS apontando para o `DC01`.
- [x] Validação de conectividade entre `CLIENT01` e `DC01` na porta WinRM (`Test-NetConnection -ComputerName 10.10.10.10 -Port 5985` -> `TcpTestSucceeded: True`).

## Documentação e Artefatos

- [`docs/architecture.md`](docs/architecture.md) — Topologia da rede isolada `iam-corp-net` (`10.10.10.0/24`), inventário de VMs e isolamento de segurança.
- [`docs/winrm-setup.md`](docs/winrm-setup.md) — Configuração segura de WinRM (`:negotiate`, restrição a `127.0.0.1`) e higiene de credenciais em memória.
- [`docs/ad-deployment.md`](docs/ad-deployment.md) — Promoção do `DC01` para `corp.lab` com DNS integrado, validação de serviços/registros SRV (`_ldap`, `_kerberos`), snapshot a frio e registro de troubleshooting (`CBS.log`, `DISM`, `dcpromo.log`).
- [`scripts/demo-winrm.ps1`](scripts/demo-winrm.ps1) — Script de validação da comunicação remota via Vagrant/WinRM.

## Roadmap do Projeto

- **M0 — Infraestrutura Base (Concluído):** VirtualBox, Vagrant, rede isolada `10.10.10.0/24`, higiene de segredos e versionamento Git.
- **M1 — Fundamentos IAM e Ciclo de Vida (Próximo):** JML (Joiner, Mover, Leaver), RBAC, princípio do menor privilégio e governança de acessos.
- **M2 — Active Directory e Domínio `corp.lab`:** Promoção do `DC01`, ingresso do `CLIENT01` no domínio, OUs, grupos (modelo AGDLP) e GPOs.
- **M3 — Automação IAM com PowerShell:** Scripts de provisionamento, auditoria de contas e relatórios de acesso.
- **M4 — Identidade Híbrida e Microsoft Entra ID:** Conceitos de sincronização, MFA, Acesso Condicional e governança em nuvem.

## Status do Projeto 1 — Active Directory (`corp.lab`)

**Progresso atual:** Em andamento (Módulo M2 — Aula 2.1 concluída)

- [x] **M0 — Infraestrutura Base:** Box Vagrant Windows Server 2025, rede interna isolada `iam-corp-net` (`10.10.10.0/24`), WinRM restrito a `127.0.0.1`, provisionamento do `CLIENT01` e versionamento seguro no GitHub.
- [x] **M2 (Etapa 1) — Promoção do `DC01`:** Instalação do AD DS via `DISM`, promoção da floresta/domínio `corp.lab` (`CORP`) com DNS integrado, validação de `NTDS`/`DNS`/`Netlogon`/`kdc`, zona integrada ao AD, registros SRV (`_ldap`/`_kerberos`) e snapshot a frio `post-dcpromo-clean` — detalhes em [`docs/ad-deployment.md`](docs/ad-deployment.md).
- [ ] **M2 (Etapa 2) — Ingresso de Estação e Autenticação:** Ingresso do `CLIENT01` em `corp.lab`, validação do perfil de firewall `Domain`, conta de usuário de teste, inspeção Kerberos (`klist`) e eventos de logon (`4624`, `4768`, `4769`).
- [ ] **M2 (Etapa 3) — Estrutura de Governança no AD:** Desenho de OUs, delegação de menor privilégio para Help Desk e aplicação do modelo **AGDLP**.
