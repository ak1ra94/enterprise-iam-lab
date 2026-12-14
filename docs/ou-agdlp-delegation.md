# Estrutura de OUs, Modelo AGDLP, Delegação de Menor Privilégio e Lockout

Este documento registra a implementação e a validação do **Projeto 1 (M2)** do laboratório `enterprise-iam-lab` no domínio Active Directory `corp.lab`. O escopo cobre segmentação organizacional por Organizational Units (OUs), controle de acesso baseado em papéis (RBAC) com o modelo **AGDLP**, delegação granular para Help Desk segundo o princípio de menor privilégio e proteção contra força bruta via **Account Lockout Policy** acompanhada de auditoria no Security Event Log.

---

## 1. Estrutura de Organizational Units (OUs)

### Por que evitar os containers padrão (`CN=Users` e `CN=Computers`)

Em uma instalação recém-promovida do Active Directory, novos usuários e computadores são criados por padrão nos containers `CN=Users` e `CN=Computers`. Em ambientes corporativos, manter objetos operacionais nesses containers introduz limitações críticas de governança:

- **Impossibilidade de vincular GPOs diretamente:** containers (`CN=`) não suportam vinculação de Group Policy Objects (GPOs), restringindo o controle granular de políticas de segurança e configuração.
- **Mistura de objetos sensíveis e operacionais:** `CN=Users` concentra contas e grupos internos de alto privilégio (como `Administrator`, `Domain Admins` e `Enterprise Admins`) junto a contas comuns, dificultando a segregação administrativa.
- **Risco em delegação de permissões:** delegar tarefas operacionais (como redefinição de senhas) em containers amplos aumenta o risco de exposição indevida de objetos privilegiados.

Para eliminar essas limitações, foi criada uma hierarquia dedicada de **10 Organizational Units** sob a raiz corporativa `OU=Corp,DC=corp,DC=lab`, separando usuários, estações, grupos de segurança e identidades privilegiadas.

### Árvore Hierárquica Implementada (`corp.lab`)

```text
DC=corp,DC=lab
└── OU=Corp
    ├── OU=Users
    │   ├── OU=Financeiro
    │   │   └── frodo.baggins@corp.lab
    │   └── OU=TI
    │       └── samwise.gamgee@corp.lab
    ├── OU=Computers
    │   └── OU=Workstations
    │       └── CLIENT01
    ├── OU=Groups
    │   ├── OU=Global
    │   │   ├── GG_Financeiro
    │   │   └── GG_HelpDesk
    │   └── OU=DomainLocal
    │       └── DL_Pasta_Financeiro_RW
    └── OU=Privileged
        └── (Isolada da delegação de Help Desk)
```

### Inventário das 10 OUs e Finalidade

| # | Distinguished Name (DN) | Finalidade | Objetos de Referência |
|---|---|---|---|
| 1 | `OU=Corp,DC=corp,DC=lab` | Raiz lógica dos objetos corporativos gerenciados | Sub-OUs operacionais e administrativas |
| 2 | `OU=Users,OU=Corp,DC=corp,DC=lab` | Agrupamento de contas de usuários padrão e escopo da delegação de Help Desk | Sub-OUs departamentais |
| 3 | `OU=Financeiro,OU=Users,OU=Corp,DC=corp,DC=lab` | Usuários do departamento Financeiro | `frodo.baggins@corp.lab` |
| 4 | `OU=TI,OU=Users,OU=Corp,DC=corp,DC=lab` | Usuários da equipe de TI / suporte | `samwise.gamgee@corp.lab` |
| 5 | `OU=Computers,OU=Corp,DC=corp,DC=lab` | Agrupamento de contas de computador | Sub-OU de estações |
| 6 | `OU=Workstations,OU=Computers,OU=Corp,DC=corp,DC=lab` | Estações de trabalho corporativas (base para políticas de endpoint) | `CLIENT01` |
| 7 | `OU=Groups,OU=Corp,DC=corp,DC=lab` | Organização centralizada de grupos de segurança do modelo AGDLP | Sub-OUs `Global` e `DomainLocal` |
| 8 | `OU=Global,OU=Groups,OU=Corp,DC=corp,DC=lab` | Grupos Globais (papéis/funções organizacionais) | `GG_Financeiro`, `GG_HelpDesk` |
| 9 | `OU=DomainLocal,OU=Groups,OU=Corp,DC=corp,DC=lab` | Grupos Domain Local (permissões sobre recursos específicos) | `DL_Pasta_Financeiro_RW` |
| 10 | `OU=Privileged,OU=Corp,DC=corp,DC=lab` | Segregação dedicada para contas/objetos administrativos de alto privilégio | Intencionalmente fora do escopo de delegação de Help Desk |

---

## 2. Modelo AGDLP (Accounts -> Global -> Domain Local -> Permissions)

O modelo **AGDLP** é o padrão recomendado pela Microsoft para implementar **Role-Based Access Control (RBAC)** no Active Directory, desacoplando a identidade do usuário das permissões diretas sobre recursos (como pastas compartilhadas e ACLs NTFS).

```mermaid
flowchart LR
    A["Account: frodo.baggins@corp.lab"] --> G["Global Group: GG_Financeiro"]
    G --> DL["Domain Local Group: DL_Pasta_Financeiro_RW"]
    DL --> P["Permissions: NTFS + Share RW (Pasta Financeiro)"]
```

### Implementação no Laboratório

| Camada AGDLP | Objeto no Domínio `corp.lab` | Localização / Recurso | Papel no Fluxo |
|---|---|---|---|
| **A — Accounts** | `frodo.baggins@corp.lab` | `OU=Financeiro,OU=Users,OU=Corp,DC=corp,DC=lab` | Identidade nominal do colaborador |
| **G — Global Group** | `GG_Financeiro` | `OU=Global,OU=Groups,OU=Corp,DC=corp,DC=lab` | Representa o papel/departamento organizacional |
| **DL — Domain Local Group** | `DL_Pasta_Financeiro_RW` | `OU=DomainLocal,OU=Groups,OU=Corp,DC=corp,DC=lab` | Representa o nível de acesso (`RW`) ao recurso específico |
| **P — Permissions** | ACL NTFS + Share SMB | `C:\Shares\Financeiro` | Concessão efetiva de leitura/escrita vinculada exclusivamente ao grupo Domain Local |

### Benefícios de Escalabilidade e Governança

1. **Acesso auditável e padronizado:** a convenção de nomenclatura (`GG_<Funcao>` e `DL_<Recurso>_<Nivel>`) torna imediata a leitura de quem possui acesso a quê durante auditorias e revisões de privilégios.
2. **Movimentações (Movers/Leavers) sem alterar ACLs NTFS:** quando um colaborador muda de área ou é desligado, o ajuste ocorre apenas na associação de grupo Global no AD, sem necessidade de reescrever ACLs em servidores de arquivos.
3. **Menor privilégio (Least Privilege):** evita concessões diretas a usuários individuais e impede proliferação de permissões órfãs ou excessivas.
4. **Reutilização entre recursos:** um mesmo grupo Global (`GG_Financeiro`) pode ser aninhado em múltiplos grupos Domain Local conforme a matriz de acesso corporativa evolui.

> **Script de referência:** para reproduzir ou padronizar a estrutura de OUs e grupos AGDLP de forma automatizada, consulte o script reutilizável [`../scripts/setup-ou-agdlp.ps1`](../scripts/setup-ou-agdlp.ps1).

---

## 3. Delegação de Menor Privilégio (Help Desk)

Para viabilizar atendimento operacional sem conceder privilégios administrativos globais (como `Domain Admins` ou `Account Operators`), foi aplicada delegação granular diretamente na árvore de OUs:

- **Grupo delegado:** `GG_HelpDesk` (membro: `samwise.gamgee@corp.lab`, em `OU=TI,OU=Users,OU=Corp,DC=corp,DC=lab`).
- **Permissão delegada:** `Reset Password` (redefinição de senha de usuários).
- **Escopo estrito:** `OU=Users,OU=Corp,DC=corp,DC=lab` (herdada para `OU=Financeiro` e `OU=TI`).
- **Exclusões intencionais de segurança:**
  - `OU=Privileged,OU=Corp,DC=corp,DC=lab` está fora da subárvore delegada;
  - Contas privilegiadas internas (`Administrator`, membros de `Domain Admins` e demais grupos protegidos) permanecem fora do escopo e resguardadas pelas proteções nativas do Active Directory.

### Matriz de Validação (Testes Positivo e Negativo)

| Cenário | Operador | Alvo | Localização do Alvo | Resultado Esperado | Resultado Verificado |
|---|---|---|---|---|---|
| **Teste Positivo** (dentro do escopo) | `samwise.gamgee@corp.lab` (`GG_HelpDesk`) | `frodo.baggins@corp.lab` | `OU=Financeiro,OU=Users,OU=Corp,DC=corp,DC=lab` | Permitido | **Permitido / Concluído com sucesso** |
| **Teste Negativo** (fora do escopo / privilegiado) | `samwise.gamgee@corp.lab` (`GG_HelpDesk`) | `Administrator` | `CN=Users,DC=corp,DC=lab` (conta privilegiada) | Bloqueado | **Bloqueado (`Access is denied`)** |

Essa dupla validação comprova não apenas que a tarefa operacional funciona (teste positivo), mas também que a fronteira de contenção de privilégios impede escalonamento lateral ou vertical por operadores de suporte (teste negativo).

---

## 4. Política de Bloqueio de Contas (Account Lockout Policy) e Auditoria

### Parâmetros Configurados

Para mitigar ataques de força bruta e *password spraying* mantendo equilíbrio operacional para usuários legítimos, foi configurada a seguinte **Account Lockout Policy** no domínio `corp.lab`:

| Parâmetro | Valor Configurado | Objetivo |
|---|---|---|
| `LockoutThreshold` | `5` tentativas inválidas | Limita tentativas consecutivas de autenticação com senha incorreta |
| `LockoutDuration` | `15 minutos` | Mantém a conta bloqueada temporariamente após atingir o limiar |
| `LockoutObservationWindow` | `15 minutos` | Define a janela de contagem antes de zerar o contador de falhas |

### Fluxo de Validação e Eventos Auditados

A efetividade da política e da trilha de auditoria foi validada em fluxo controlado no laboratório:

1. **Simulação controlada de falhas de logon:** execução de tentativas consecutivas com credenciais inválidas até atingir o limiar (`5`), acionando o bloqueio da conta de teste.
2. **Inspeção do Security Event Log no `DC01`:** verificação dos eventos correlacionados de autenticação e bloqueio:

| Event ID | Descrição | Relevância em IAM e Resposta a Incidentes |
|---|---|---|
| `4625` | Falha de logon (*An account failed to log on*) | Registra cada tentativa malsucedida, código de falha e origem |
| `4740` | Conta bloqueada (*A user account was locked out*) | Confirma o disparo efetivo do lockout e identifica o computador chamador (*Caller Computer Name*) |
| `4768` | Solicitação de Kerberos TGT (*A Kerberos authentication ticket (TGT) was requested*) | Evidencia pré-autenticação Kerberos e falhas/sucessos na obtenção do ticket inicial |
| `4769` | Solicitação de Kerberos TGS (*A Kerberos service ticket was requested*) | Rastreia solicitações de acesso a serviços autenticados no domínio |

3. **Recuperação controlada:** após confirmação do bloqueio e coleta de evidências nos logs, o desbloqueio operacional da conta foi validado utilizando o cmdlet nativo `Unlock-ADAccount`.

> **Script de auditoria:** consulte [`../scripts/audit-ad-security.ps1`](../scripts/audit-ad-security.ps1) para inspeção consolidada da política de lockout, contas bloqueadas e eventos de segurança (`4624`, `4625`, `4740`, `4768`, `4769`) no `DC01`.

---

## Documentos e Scripts Relacionados

- [`../README.md`](../README.md) — Visão geral do repositório e progresso dos marcos do laboratório
- [`architecture.md`](architecture.md) — Topologia, inventário de VMs, rede isolada e controles de segurança
- [`ad-deployment.md`](ad-deployment.md) — Promoção do `DC01`, DNS hardening e ingresso do `CLIENT01` em `corp.lab`
- [`../scripts/setup-ou-agdlp.ps1`](../scripts/setup-ou-agdlp.ps1) — Script reutilizável para criação de OUs e estrutura AGDLP
- [`../scripts/audit-ad-security.ps1`](../scripts/audit-ad-security.ps1) — Script reutilizável de auditoria de segurança e eventos do AD
