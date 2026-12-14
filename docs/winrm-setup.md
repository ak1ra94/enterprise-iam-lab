# Configuração de WinRM e Gerenciamento Remoto (Baseline M0)

Este documento registra o **baseline de gerenciamento remoto do marco M0** do `enterprise-iam-lab`, responsável por conectar o host **Windows 11 (Host)** ao guest **Windows Server 2025** por meio de **VirtualBox NAT Loopback** e **WinRM**, viabilizando orquestração reproduzível via **Vagrant**.

---

## 1. Visão Geral do Baseline M0

O objetivo do M0 foi estabelecer uma camada de automação remota limpa, reproduzível e segura para o laboratório antes dos estudos de fundamentos IAM (M1) e da implantação do Active Directory e controles de governança (M2):

- **Host:** Windows 11 (Host) com VirtualBox `7.2.22` e Vagrant `2.4.9`.
- **Guest Base:** Windows Server 2025 Standard Eval (build `26100`), generalizado com Sysprep e empacotado como box imutável `iam/windows-server-2025-base`.
- **Canal de Automação:** WinRM sobre encaminhamento de porta NAT restrito ao loopback do host (`127.0.0.1:55985 -> 5985`).
- **Autenticação e Proteção de Mensagem:** protocolo `:negotiate`, autenticação `Basic` desabilitada e `AllowUnencrypted = false`.

---

## 2. Topologia do Canal WinRM

```mermaid
flowchart LR
    Host["Windows 11 (Host) - Vagrant / PowerShell"]
    NAT["VirtualBox NAT Loopback - 127.0.0.1:55985 -> 5985"]
    Guest["Windows Server 2025 Guest - WinRM :negotiate"]

    Host -->|"HTTP + Negotiate (Criptografia de Mensagem)"| NAT
    NAT -->|"Porta 5985 interna"| Guest
```

A vinculação explícita ao endereço `127.0.0.1` garante que a porta de gerenciamento `55985` aceite conexões **somente a partir do próprio host**, sem exposição na rede local (LAN).

---

## 3. Configuração de Referência (Guest e VirtualBox)

### 3.1 Preparação do Serviço WinRM no Guest (Windows Server 2025)

Na imagem base, o serviço WinRM é configurado para aceitar autenticação Negotiate e rejeitar tráfego não criptografado e autenticação básica:

```powershell
# Habilitar WinRM e definir inicialização automática
Enable-PSRemoting -Force
Set-Service -Name WinRM -StartupType Automatic

# Reforçar parâmetros de serviço (Basic desabilitado e sem tráfego não criptografado)
winrm set winrm/config/service/auth '@{Basic="false";Negotiate="true"}'
winrm set winrm/config/service '@{AllowUnencrypted="false"}'
```

No Firewall do Windows do guest, o tráfego de entrada na porta TCP `5985` é permitido para o perfil de gerenciamento utilizado pela interface NAT do VirtualBox.

### 3.2 Encaminhamento de Porta NAT no VirtualBox

O mapeamento de loopback pode ser gerenciado pelo `Vagrantfile` ou verificado/configurado diretamente via CLI do VirtualBox (`VBoxManage.exe`):

```powershell
# Exemplo de referência usando VBoxManage.exe no PATH (ou <caminho-do-VirtualBox>\VBoxManage.exe)
VBoxManage.exe modifyvm "IAM-DC01" --natpf1 "winrm,tcp,127.0.0.1,55985,,5985"
```

---

## 4. Integração com Vagrant e Validação

A integração com o Vagrant utiliza o [`../Vagrantfile`](../Vagrantfile) na raiz do repositório, configurando:

- `config.vm.communicator = "winrm"`
- `config.winrm.transport = :negotiate`
- `config.winrm.guest_port = 5985` e `config.vm.network "forwarded_port", guest: 5985, host: 55985, host_ip: "127.0.0.1", id: "winrm", auto_correct: false`
- Credencial injetada em tempo de execução por meio da variável de ambiente `IAM_WINRM_PASSWORD`, sem valores fixos em código.

### Execução de Verificação no Host

Antes de executar comandos Vagrant ou o script de validação [`../scripts/demo-winrm.ps1`](../scripts/demo-winrm.ps1), a senha da sessão é definida apenas na memória do shell atual:

```powershell
$env:IAM_WINRM_PASSWORD = "<sua-senha-de-laboratorio>"
vagrant status
```

O script [`../scripts/demo-winrm.ps1`](../scripts/demo-winrm.ps1) fornece um exemplo reproduzível de execução remota validando conectividade e resposta do guest via WinRM.

---

## 5. Controles de Segurança e Higiene de Credenciais

As práticas abaixo governam o uso do canal WinRM neste repositório:

1. **Zero segredos em código:** a senha administrativa nunca é gravada no `Vagrantfile`, em scripts PowerShell ou na documentação; a injeção ocorre exclusivamente pela variável de ambiente `IAM_WINRM_PASSWORD` em tempo de execução.
2. **Imagem base pós-Sysprep:** a box `iam/windows-server-2025-base` passa por Sysprep antes do empacotamento, assegurando identidade limpa (SID único) e ausência de resíduos de sessão em novas VMs.
3. **Isolamento por loopback:** o encaminhamento NAT está vinculado exclusivamente a `127.0.0.1:55985`, impedindo acesso externo a partir de outros dispositivos da rede.
4. **Limitação consciente de transporte (Lab vs. Produção):** o uso de WinRM sobre HTTP (`5985`) com `:negotiate` e `AllowUnencrypted = false` aplica criptografia de payload no nível da mensagem (via Negotiate/Kerberos/NTLM), porém é uma escolha pragmática **restrita a laboratório local isolado**. Em ambientes corporativos de produção, recomenda-se **WinRM sobre HTTPS/TLS (`5986`)** respaldado por PKI interna e certificados confiáveis.

---

## 6. Checklist de Validação M0 (Concluído)

- [x] Imagem base Windows Server 2025 preparada com Sysprep e snapshot `pre-packaging-clean`
- [x] Box Vagrant `iam/windows-server-2025-base` empacotada e validada
- [x] Serviço WinRM habilitado no guest com `Negotiate = true`, `Basic = false` e `AllowUnencrypted = false`
- [x] Port forwarding NAT restrito ao loopback do host (`127.0.0.1:55985 -> 5985`)
- [x] Injeção de credencial via `IAM_WINRM_PASSWORD` sem exposição de segredos no repositório
- [x] Conectividade e execução remota validadas via Vagrant e [`../scripts/demo-winrm.ps1`](../scripts/demo-winrm.ps1)

---

## Documentos e Scripts Relacionados

- [`../README.md`](../README.md) — Visão geral do projeto e status dos marcos
- [`../Vagrantfile`](../Vagrantfile) — Definição do provedor VirtualBox e comunicador WinRM
- [`../scripts/demo-winrm.ps1`](../scripts/demo-winrm.ps1) — Script de demonstração e validação de acesso remoto WinRM
- [`architecture.md`](architecture.md) — Arquitetura atual do laboratório (`DC01`, `CLIENT01` e `iam-corp-net`)
- [`ad-deployment.md`](ad-deployment.md) — Promoção do domínio `corp.lab` e ingresso de estação
