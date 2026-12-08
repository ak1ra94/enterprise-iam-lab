# Implantação do Active Directory (`corp.lab`) — `DC01`

Documentação técnica da instalação do **Active Directory Domain Services (AD DS)**, promoção do primeiro Domain Controller (`DC01`) da floresta **`corp.lab`** com **DNS integrado**, validação dos serviços críticos e registros **SRV**, higiene operacional de snapshots e troubleshooting real realizado durante o provisionamento.

---

## 1. Escopo e Arquitetura do Ambiente

| Componente | Especificação Validada |
|---|---|
| **Domínio / Floresta (FQDN)** | `corp.lab` |
| **Nome NetBIOS** | `CORP` |
| **Domain Controller** | `DC01` (VM VirtualBox `IAM-DC01`, gerenciada via Vagrant) |
| **Sistema Operacional** | Windows Server 2025 Standard Evaluation (Image Version `10.0.26100.32230`) |
| **Automação / Acesso Remoto** | Vagrant `2.4.9` + WinRM (`:negotiate`, port forwarding restrito a `127.0.0.1:55985 -> 5985`) |
| **Adaptador 1 (`Ethernet`)** | NAT (gerenciamento Vagrant/WinRM) |
| **Adaptador 2 (`Ethernet 2`)** | Rede Interna `iam-corp-net` — IPv4 estático `10.10.10.10/24` (`PrefixOrigin: Manual`) |
| **Cliente DNS (pós-promoção)** | `127.0.0.1` (`Ethernet` e `Ethernet 2`) |
| **Proteção de Baseline** | Snapshot a frio `post-dcpromo-clean` na VM `IAM-DC01` (`IAM-WS2025-BASE` preservada intacta) |

### Segurança e Higiene Aplicadas
- Nenhuma senha de administrador ou **DSRM (*Directory Services Restore Mode*)** é armazenada em código, variáveis persistentes ou histórico do repositório.
- A credencial WinRM do host é carregada apenas em memória na sessão ativa do PowerShell (`Env:IAM_WINRM_PASSWORD` via `Get-Credential`) e removida ao encerrar o laboratório.
- A promoção da floresta foi executada de forma interativa no console elevado do `DC01` para manter a senha DSRM mascarada fora de linhas de comando remotas.

---

## 2. Instalação do AD DS e Validação de Pré-Requisitos

Após diagnosticar concorrência de disco causada pelo Windows Update no motor CBS (detalhada na Seção 5), o núcleo da função **AD DS** foi habilitado diretamente via **DISM** a partir do host Windows via WinRM:

```powershell
vagrant winrm -c 'dism /online /enable-feature /featurename:DirectoryServices-DomainController /all /norestart'
```

**Evidência de conclusão:** progresso até `100.0%` com retorno `The operation completed successfully.`

### Verificação de Features, Módulo de Promoção e Rede

```powershell
vagrant winrm -c 'Get-WindowsFeature AD-Domain-Services, RSAT-AD-PowerShell | Format-Table Name, InstallState -AutoSize | Out-String; Get-Module -ListAvailable ADDSDeployment | Format-Table Name, Version -AutoSize | Out-String; Get-NetIPAddress -IPAddress 10.10.10.10 | Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin -AutoSize | Out-String'
```

**Saída validada:**

```text
Name               InstallState
----               ------------
AD-Domain-Services    Installed
RSAT-AD-PowerShell    Installed

Name           Version
----           -------
ADDSDeployment 1.0.0.0

InterfaceAlias IPAddress   PrefixLength PrefixOrigin
-------------- ---------   ------------ ------------
Ethernet 2     10.10.10.10           24       Manual
```

---

## 3. Promoção do `DC01` para a Floresta `corp.lab`

Executado em PowerShell elevado diretamente no console da VM **`IAM-DC01`**:

```powershell
Install-ADDSForest `
  -DomainName "corp.lab" `
  -DomainNetbiosName "CORP" `
  -InstallDns:$true `
  -CreateDnsDelegation:$false `
  -Force
```

### Decisões Técnicas dos Parâmetros
- `-InstallDns:$true`: instala a função DNS Server e cria a zona primária `corp.lab` integrada ao Active Directory.
- `-CreateDnsDelegation:$false`: evita erro esperado de delegação em ambiente de laboratório isolado sem zona pai externa `.lab`.
- `-Force`: dispensa a confirmação final interativa após passar nos pré-requisitos, mantendo obrigatória a digitação segura da senha **DSRM**.
- **Avisos esperados (`WARNING`) observados:** ausência de IP estático no adaptador NAT/IPv6 e impossibilidade de criar delegação em zona pai inexistente — ambos esperados na topologia isolada do laboratório.

### Evidência no Log Oficial (`C:\Windows\debug\dcpromo.log`)

Durante a promoção, as funções pré-requisito `GPMC` e `DNS` foram instaladas automaticamente e o log oficial confirmou o encerramento com código `0` (sucesso) antes do reinício automático:

```text
12/08/2026 06:05:37 [INFO] The attempted domain controller operation has completed
12/08/2026 06:05:37 [INFO] Updating service status to 4
12/08/2026 06:05:37 [INFO] DsRolepSetOperationDone returned 0
```

---

## 4. Validação Pós-Promoção (Serviços, Zona DNS e Registros SRV)

Após o reboot automático do `DC01` (tela de login atualizada para `CORP\Administrator`), a validação completa foi executada pelo host via `vagrant winrm`:

```powershell
vagrant winrm -c 'Get-CimInstance Win32_ComputerSystem | Format-Table Name, Domain, PartOfDomain -AutoSize | Out-String; Get-Service NTDS, DNS, Netlogon, kdc | Format-Table Name, Status, StartType -AutoSize | Out-String; Get-DnsServerZone -Name corp.lab | Format-Table ZoneName, ZoneType, IsDsIntegrated -AutoSize | Out-String; Resolve-DnsName -Name _ldap._tcp.dc._msdcs.corp.lab -Type SRV | Format-Table Name, NameTarget, Port -AutoSize | Out-String; Resolve-DnsName -Name _kerberos._tcp.dc._msdcs.corp.lab -Type SRV | Format-Table Name, NameTarget, Port -AutoSize | Out-String'
```

### Resultados Confirmados

#### Identidade do Domínio
```text
Name Domain   PartOfDomain
---- ------   ------------
DC01 corp.lab         True
```

#### Serviços Críticos do Domain Controller
```text
Name      Status StartType
----      ------ ---------
DNS      Running Automatic
kdc      Running Automatic
Netlogon Running Automatic
NTDS     Running Automatic
```

| Serviço | Papel na Operação de IAM |
|---|---|
| `NTDS` | Motor do banco de dados do Active Directory (`NTDS.dit`) e atendimento LDAP. |
| `kdc` | *Key Distribution Center* — emissão de tickets Kerberos (`TGT` e `TGS`). |
| `Netlogon` | Canal seguro de autenticação e registro dinâmico dos registros SRV no DNS. |
| `DNS` | Resolução interna de nomes e localização dinâmica de controladores de domínio. |

#### Zona DNS Integrada ao AD e Registros SRV
```text
ZoneName ZoneType IsDsIntegrated
-------- -------- --------------
corp.lab Primary            True

Name                          NameTarget    Port
----                          ----------    ----
_ldap._tcp.dc._msdcs.corp.lab dc01.corp.lab  389

Name                              NameTarget    Port
----                              ----------    ----
_kerberos._tcp.dc._msdcs.corp.lab dc01.corp.lab   88
```

#### Configuração de Cliente DNS no `DC01`
```powershell
vagrant winrm -c 'Get-DnsClientServerAddress -AddressFamily IPv4 | Format-Table InterfaceAlias, ServerAddresses -AutoSize'
```

```text
InterfaceAlias              ServerAddresses
--------------              ---------------
Ethernet                    {127.0.0.1}
Ethernet 2                  {127.0.0.1}
Loopback Pseudo-Interface 1 {}
```

---

## 5. Registro de Troubleshooting Real

Em vez de recriar a VM diante de falhas de provisionamento, todos os incidentes foram investigados por evidência em logs e processos do sistema:

| # | Sintoma / Erro | Categoria | Causa Raiz Identificada | Resolução Aplicada |
|---|---|---|---|---|
| **1** | `Install-WindowsFeature` encerrou com `OperationTimeout` / `GetAlterationState__CallCycleTimeout`. | Instalação / Concorrência CBS | Análise do `CBS.log` mostrou `RebootPending: False`, porém o serviço `wuauserv` (Windows Update) havia disparado varreduras `DetectUpdate`, mantendo `TrustedInstaller` e `TiWorker` ocupados (até `832.6s` de CPU) em disco. | Parada do `wuauserv`, reinício limpo via `vagrant reload --no-provision` para liberar o `TiWorker` e instalação do AD DS via `DISM` (`DirectoryServices-DomainController`). |
| **2** | `vagrant winrm` retornou `password is a required option (RuntimeError)` em nova aba do terminal. | Sessão / Autenticação local | Por higiene de segredos, `Env:IAM_WINRM_PASSWORD` não é persistida em disco nem no perfil do usuário. | Recarregamento da credencial apenas em memória via `Get-Credential`. |
| **3** | `vagrant winrm` retornou `The machine with the name 'Based' was not found`. | Parsing de argumentos no Host | Aspas duplas internas com espaços (`Component Based Servicing`) quebraram os argumentos passados ao executável `vagrant.exe`. | Uso de wildcard sem espaços (`Component*Servicing`) para resolução nativa dentro da VM. |
| **4** | `Install-ADDSForest` retornou `Cannot convert 'System.String' to 'SwitchParameter'` no parâmetro `-Force`. | Sintaxe no console | Colagem duplicada do comando na mesma linha (`-Force:$trueInstall-ADDSForest...`). | Limpeza da linha e execução única utilizando `-Force`. |
| **5** | Console aparentou travar em `Verifying prerequisites for domain controller operation…`. | Processamento em segundo plano | Monitoramento remoto via WinRM (`Get-Process TiWorker`, `Get-WindowsFeature DNS, GPMC` e `CBS.log`) provou que o `TiWorker` (`PID 6188`, `293.18s` de CPU) estava instalando `GPMC` e `DNS` em segundo plano antes de iniciar o `dcpromo.log`. | Operação mantida sem interrupção (`Ctrl+C` evitado) até a instalação do `DNS` e o código de sucesso `0` no `dcpromo.log`. |

---

## 6. Snapshot Consistente e Encerramento Seguro

Para evitar risco de dessincronização do banco `NTDS.dit` (*USN rollback*), o snapshot do Domain Controller foi criado **exclusivamente a frio** (VM desligada de forma controlada):

```powershell
# 1. Desligamento limpo do DC01
vagrant halt

# 2. Confirmação de que nenhuma VM está em execução
& "D:\Aplicativos\VirtualBox\VBoxManage.exe" list runningvms

# 3. Criação do snapshot baseline pós-promoção
& "D:\Aplicativos\VirtualBox\VBoxManage.exe" snapshot "IAM-DC01" take "post-dcpromo-clean" `
  --description "DC01 promovido para corp.lab com AD DS e DNS integrado validados"

# 4. Remoção da credencial temporária da memória do Host
Remove-Item Env:IAM_WINRM_PASSWORD -ErrorAction SilentlyContinue
Test-Path Env:IAM_WINRM_PASSWORD   # Retorno esperado: False
```

---

## 7. Próxima Etapa Planejada

- Ingressar a estação **`CLIENT01`** (`10.10.10.20/24`, DNS `10.10.10.10`) no domínio `corp.lab`.
- Validar criação da conta de computador no AD, mudança do perfil de firewall para `Domain`, emissão de tickets Kerberos (`klist`) e eventos de autenticação (`4624`, `4768`, `4769`).