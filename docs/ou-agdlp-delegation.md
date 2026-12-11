# Arquitetura de OUs, Modelo AGDLP, Delegação e Auditoria (`corp.lab`)

Este documento registra a estruturação de governança de identidades e acessos implementada no Active Directory do domínio `corp.lab` (`DC01`), seguindo o princípio do menor privilégio.

## 1. Estrutura de Organizational Units (OUs)

Para evitar o uso dos containers padrão (`CN=Users` e `CN=Computers`) — que não aceitam vínculo direto de GPOs e concentram objetos sensíveis do domínio — foi criada uma árvore dedicada com **10 OUs** sob `OU=Corp,DC=corp,DC=lab`:

```text
DC=corp,DC=lab
└── OU=Corp
    ├── OU=Users
    │   ├── OU=Financeiro      (frodo.baggins@corp.lab)
    │   └── OU=TI              (samwise.gamgee@corp.lab)
    ├── OU=Computers
    │   └── OU=Workstations    (CLIENT01)
    ├── OU=Groups
    │   ├── OU=Global          (GG_Financeiro, GG_HelpDesk)
    │   └── OU=DomainLocal     (DL_Pasta_Financeiro_RW)
    └── OU=Privileged          (Isolada da delegação de Help Desk)
