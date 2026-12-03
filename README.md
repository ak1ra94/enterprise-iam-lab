# Enterprise IAM Lab

Laboratório prático de **Identity and Access Management (IAM)** focado em administração de identidades, Active Directory, governança de acessos e automação com PowerShell em ambiente corporativo simulado.

## Arquitetura do Laboratório (Rede Isolada)

O ambiente opera em uma rede interna isolada (`iam-corp-net` — `10.10.10.0/24`) no VirtualBox, garantindo segmentação e segurança sem expor o controlador de domínio à internet.

| Hostname | Sistema Operacional | Função | Provisionamento | IP Interno (`iam-corp-net`) | DNS |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **DC01** | Windows Server 2025 Standard Evaluation | Controlador de Domínio (planejado: `corp.lab`) | Vagrant + VirtualBox | `10.10.10.10/24` | `127.0.0.1` / `10.10.10.10` |
| **CLIENT01** | Windows 11 Enterprise Evaluation (64-bit) | Estação de trabalho corporativa | VirtualBox | `10.10.10.20/24` | `10.10.10.10` |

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

## Roadmap do Projeto

- **M0 — Infraestrutura Base (Concluído):** VirtualBox, Vagrant, rede isolada `10.10.10.0/24`, higiene de segredos e versionamento Git.
- **M1 — Fundamentos IAM e Ciclo de Vida (Próximo):** JML (Joiner, Mover, Leaver), RBAC, princípio do menor privilégio e governança de acessos.
- **M2 — Active Directory e Domínio `corp.lab`:** Promoção do `DC01`, ingresso do `CLIENT01` no domínio, OUs, grupos (modelo AGDLP) e GPOs.
- **M3 — Automação IAM com PowerShell:** Scripts de provisionamento, auditoria de contas e relatórios de acesso.
- **M4 — Identidade Híbrida e Microsoft Entra ID:** Conceitos de sincronização, MFA, Acesso Condicional e governança em nuvem.
