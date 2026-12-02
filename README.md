# Enterprise Active Directory & IAM Lab

Laboratório corporativo isolado desenvolvido para prática operacional de **Identity and Access Management (IAM)**, administração de **Active Directory Domain Services (AD DS)**, controle de acesso baseado em papéis (**RBAC**), segurança de identidades e troubleshooting.

> **Status do Projeto:** Em construção — **Fase M0 (Infraestrutura Base)** concluída e validada em `02/12/2026`.

---

## Objetivo de Negócio

Simular um ambiente corporativo controlado para aplicar, documentar e validar rotinas reais de **IAM Operations**, incluindo:

- Provisionamento seguro de infraestrutura isolada para testes de identidade.
- Estruturação de domínio Active Directory (`corp.lab`), Unidades Organizacionais (OUs) e grupos de segurança (modelo AGDLP).
- Gestão do ciclo de vida de identidades (**Joiner, Mover, Leaver — JML**).
- Controle de acesso a recursos (NTFS/SMB), delegação administrativa, GPOs e auditoria de eventos.

---

## Arquitetura do Laboratório

O ambiente opera em uma rede interna isolada no VirtualBox (**`iam-corp-net` — `10.10.10.0/24`**), garantindo que todo o tráfego de autenticação e domínio permaneça segregado da rede externa e da internet.

| Hostname | Sistema Operacional | Função | IP (Rede Isolada) | DNS | Gerenciamento | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`DC01`** | Windows Server 2025 Standard Eval | Controlador de Domínio *(AD DS planejado)* | `10.10.10.10/24` | `10.10.10.10` *(planejado)* | Vagrant + WinRM (NAT local) | Infra base validada |
| **`CLIENT01`** | Windows 11 Enterprise Eval (64-bit) | Estação corporativa cliente | `10.10.10.20/24` | `10.10.10.10` | VirtualBox (snapshot limpo) | Infra base validada |

### Decisões de Arquitetura e Segurança

- **Isolamento de rede:** O `DC01` utiliza dois adaptadores — NAT (exclusivo para gerenciamento local via WinRM pelo Vagrant) e Rede Interna (`virtualbox__intnet: "iam-corp-net"`). O `CLIENT01` opera apenas na rede interna isolada.
- **Higiene de segredos:** Nenhuma senha, token ou credencial é armazenada no `Vagrantfile` ou no repositório. A autenticação WinRM consome exclusivamente a variável de ambiente temporária `IAM_WINRM_PASSWORD`, carregada via `SecureString` em memória e removida ao fim de cada sessão.
- **WinRM seguro:** Transporte configurado com `:negotiate` e `basic_auth_only = false`.
- **Proteção por snapshots:** A VM-base (`IAM-WS2025-BASE`) está protegida com o snapshot `pre-packaging-clean` e a estação `IAM-CLIENT01` com o snapshot `clean-pre-domain` antes do ingresso no domínio.
- **Controle de versionamento:** `.gitignore` configurado para bloquear `.vagrant/`, arquivos `.box`, imagens de disco virtual (`.vdi`, `.vmdk`, `.ova`), logs e arquivos de segredos.

---

## Tecnologias Utilizadas

- **Virtualização:** Oracle VirtualBox `7.2.22`
- **Infraestrutura como Código (Lab):** HashiCorp Vagrant `2.4.9` (box privada local `iam/windows-server-2025-base`)
- **Sistemas Operacionais:** Windows Server 2025 Standard Evaluation & Windows 11 Enterprise Evaluation
- **Automação e Gerenciamento Remoto:** PowerShell & WinRM (`:negotiate`)
- **Versionamento:** Git CLI & GitHub

---

## Como Subir o `DC01` com Segurança (Host Windows)

1. Carregue a senha do `Administrator` do `DC01` na sessão atual do PowerShell (sem exibir em texto puro):

```powershell
$sec = Read-Host "Digite a senha do Administrator do DC01" -AsSecureString
$env:IAM_WINRM_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
Remove-Variable sec
```

2. Valide e inicialize a máquina virtual:

```powershell
vagrant validate
vagrant up
```

3. Ao encerrar a sessão, desligue a VM e limpe a variável de ambiente:

```powershell
vagrant halt
Remove-Item Env:IAM_WINRM_PASSWORD -ErrorAction SilentlyContinue
Test-Path Env:IAM_WINRM_PASSWORD # Esperado: False
```

---

## Testes e Evidências Reais (M0)

- **Provisionamento via Vagrant + WinRM:** `vagrant up` a partir da box local `iam/windows-server-2025-base`, com alteração automática de hostname para `DC01` e autenticação validada via `vagrant winrm -c "hostname; whoami"` (`dc01\administrator`).
- **Aplicação de IP fixo no `DC01`:** Confirmado `10.10.10.10/24` na interface privada via `Get-NetIPAddress` sobre WinRM.
- **Conectividade ponta a ponta na rede isolada (`iam-corp-net`):** Validada a partir do `CLIENT01` (`10.10.10.20`) até o `DC01` (`10.10.10.10`) na porta WinRM (`5985`):

```text
ComputerName     : 10.10.10.10
RemoteAddress    : 10.10.10.10
RemotePort       : 5985
InterfaceAlias   : Ethernet
SourceAddress    : 10.10.10.20
TcpTestSucceeded : True
```

---

## Troubleshooting Documentado

| Problema Encontrado | Causa Raiz | Solução Aplicada |
| :--- | :--- | :--- |
| `vagrant validate` retornou `winrm.password cannot be nil` | Variável `IAM_WINRM_PASSWORD` removida por política de higiene de segredos ao encerrar a sessão anterior. | Carregamento temporário em memória com `Read-Host -AsSecureString` antes da validação. |
| Tela preta no boot inicial do `IAM-CLIENT01` | Configuração padrão de vídeo / Aceleração 3D e perda da janela de captura do prompt UEFI de boot da ISO. | Ajuste da memória de vídeo para 128 MB (`VBoxSVGA`), desativação da Aceleração 3D e captura imediata do boot óptico. |
| Área de transferência indisponível no `CLIENT01` | VirtualBox Guest Additions ainda não instalado e compartilhamento desativado por padrão. | Ativação da Área de Transferência Bidirecional e instalação do `VBoxWindowsAdditions`. |
| `New-NetIPAddress` retornou `Instance MSFT_NetIPAddress already exists` | O IP `10.10.10.20/24` já estava atribuído manualmente à interface `Ethernet`. | Validação via `Get-NetIPAddress` confirmando `PrefixOrigin: Manual` ativo. |

---

## Limitações Atuais e Roadmap

- **Limitações:** A box do `DC01` foi empacotada sem Sysprep por se tratar de um único servidor Windows no lab inicial (Sysprep será adotado caso sejam adicionados múltiplos servidores membros no domínio). O Active Directory Domain Services (AD DS) ainda não foi instalado.
- **Próximas etapas:**
  - [x] **M0:** Provisionamento de infraestrutura base (`DC01` + `CLIENT01`), rede isolada `10.10.10.0/24` e versionamento seguro.
  - [ ] **M2:** Promoção do `DC01` para o domínio `corp.lab`, criação de OUs, ~30 identidades fictícias, grupos RBAC/AGDLP e ingresso do `CLIENT01` no domínio.
  - [ ] **M2:** Compartilhamentos NTFS/SMB, GPOs de segurança, delegação administrativa e auditoria de eventos.
  - [ ] **M3:** Scripts PowerShell para automação do ciclo de vida JML (Joiner, Mover, Leaver).