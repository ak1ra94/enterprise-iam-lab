
# Enterprise Active Directory & IAM Lab

**Status:** Base VM preparation assessed; Vagrant deployment pending (2026-11-24)

## Overview

A hands-on laboratory focused on Identity & Access Management (IAM), Windows Server administration, Active Directory and enterprise access control.

The project aims to simulate common identity administration scenarios in a controlled corporate environment.

All implementations, configurations and troubleshooting procedures will be documented as they are completed and validated.

## Objectives

- Deploy a Windows Server environment
- Configure an Active Directory domain
- Manage users, groups and organizational units
- Implement role-based access control (RBAC)
- Configure NTFS and shared folder permissions
- Simulate identity lifecycle processes
- Investigate authentication and authorization issues
- Automate administrative tasks using PowerShell
- Document security controls and audit procedures

## Technologies

- Windows Server 2025
- Windows 11
- Active Directory Domain Services
- PowerShell
- Oracle VirtualBox
- HashiCorp Vagrant
- Git and GitHub

Some technologies are planned for later stages and have not yet been implemented.

## Planned Architecture

| Component | Configuration |
|---|---|
| Host | Windows 11 |
| Hypervisor | VirtualBox |
| Automation | Vagrant |
| DC01 | Windows Server 2025 |
| CLIENT01 | Windows 11 Enterprise |
| Internal Network | 10.10.10.0/24 |
| DC01 IP | 10.10.10.10 |
| CLIENT01 IP | 10.10.10.20 |
| Domain | corp.lab (provisional) |

The internal network and domain have not yet been configured.

## Implementation Progress

### Completed

- [x] Host environment assessment
- [x] VirtualBox installation and validation
- [x] Vagrant installation and validation
- [x] Laboratory directory structure
- [x] Windows Server 2025 installation
- [x] Initial VM hardware and network verification
- [x] Initial Vagrantfile syntax validation

- [x] WinRM service, listener and authentication diagnostics (2026-11-23)
- [x] Local-only NAT forwarding for WinRM remote management
- [x] Host-to-guest authenticated Negotiate and PowerShell execution
- [x] VirtualBox Guest Additions service running
- [x] Guest Additions version verified against host (2026-11-24)
- [x] Administrator password rotation reported and current credential tested via WinRM
- [x] WinRM communicator configuration validated with a temporary environment variable
- [x] NAT forwarding persistence and authenticated execution verified after a full shutdown/start cycle
- [x] Standalone server, installed roles, local accounts and administrator membership inventoried
- [x] Host and guest storage capacity assessed

### Pending

- [ ] Evaluate Windows image generalization and per-machine credential rotation before packaging
- [ ] Verify shared folders and Vagrant communicator end-to-end
- [ ] Vagrant base box creation
- [ ] First successful Vagrant deployment
- [ ] DC01 deployment
- [ ] CLIENT01 deployment
- [ ] Isolated laboratory network
- [ ] Active Directory installation
- [ ] User and group management
- [ ] Access control implementation
- [ ] PowerShell automation
- [ ] Authentication troubleshooting
- [ ] Access auditing

## Security Considerations

- All activities are restricted to personal lab systems.
- No production credentials or sensitive data will be published.
- Domain controllers will not be directly exposed to the internet.
- Security configurations will be documented and validated.
- Planned activities will not be represented as completed work.

## Documentation

- [WinRM setup and validation](docs/winrm-setup.md): real results from the November 23, 2026 lab
- [Architecture](docs/architecture.md): confirmed management path and separately marked future AD topology
- [WinRM demo script](scripts/demo-winrm.ps1): credential-prompted, sanitized remote verification
- [Git ignore rules](.gitignore): excludes local VM artifacts and common secret files

**Validated milestone (2026-11-23):** Windows 11 host successfully authenticated to the Windows Server 2025 evaluation guest through a loopback-only VirtualBox NAT forwarding rule and executed remote PowerShell commands via WinRM/Negotiate. This is a host-to-guest infrastructure milestone, not proof of a deployed Active Directory domain or Vagrant-managed VM.

**Validated milestone (2026-11-24):** Guest Additions matched the installed VirtualBox version. A failed executable-path lookup was resolved through service and command discovery. Vagrant configuration validation initially failed because the password environment variable was absent; validation succeeded after temporary credential injection. The NAT forwarding rule persisted across a full shutdown/start cycle, and TCP, WS-Man and authenticated PowerShell execution succeeded again. The guest remains a standalone server without AD DS installed; only the built-in Administrator was listed as a direct member of the local Administrators group. Image generalization, packaging and actual Vagrant-managed authentication remain pending.

## Learning and Validation Log

**2026-11-25 — Foundational knowledge review (theory only)**

- Reviewed virtualization, Guest Additions, Vagrant, WinRM, NAT, credential handling and layered troubleshooting.
- Reinforced authentication versus authorization, Kerberos, LDAP, identity lifecycle management, domain membership versus network profile, and well-known Windows security identifiers (SIDs).
- Completed a 20-question self-assessment with 18 correct answers (90%), followed by a targeted six-question corrective assessment with six correct answers (100%).
- No infrastructure changes were made during this session. The last validated technical milestone remains 2026-11-24. Image preparation, box packaging and the first Vagrant-managed deployment remain pending.

**2026-11-26 — SESSION 06: IAM operations and access risk assessment (theory only)**

Completed a guided, multiple-choice corporate simulation in a fictional financial services environment. No production systems, real identities, lab configurations or security incidents were involved.

| Assessment | Correct answers | Score |
|---|---:|---:|
| Retention review | 3/3 | 100% |
| IAM service desk scenarios | 15/15 | 100% |
| Access risk assessment | 1/3 | 33.33% |
| Mock technical interview | 4/5 | 80% |
| **Total** | **23/26** | **88.46%** |

Five simulated tickets covered application authorization, mover lifecycle and segregation of duties (SoD), recurring account lockouts, privileged access management (PAM/JIT), and offboarding with residual access and service credential dependencies.

Additional study covered access certification, compensating controls, inherent and residual risk, session revocation, non-human identities, and emergency access governance.

**Learning gaps identified:** risk-based prioritization, proportionate remediation of audit findings, and Active Directory permission architecture (OUs versus security groups, RBAC, AGDLP and ACLs).

**Next steps:** targeted retention review followed by practical validation of AD group and permission concepts when the lab is available. Resume base image preparation, secure credential handling, box packaging and Vagrant deployment from the last validated technical checkpoint (2026-11-24).

These results measure recognition of appropriate decisions in a guided theoretical assessment, not independent technical execution, actual ticket resolution or professional certification. No infrastructure changes were made.

**2026-11-27 — Informal retention review and schedule revision**

- Optional review material was provided on IAM fundamentals, JML, OUs versus security groups, AGDLP, risk prioritization, proportionate remediation and laboratory infrastructure.
- No completed assessment or new score was reported. The cumulative recorded assessment remains 60/68 (88.24%).
- SESSION 07 remains pending. No infrastructure changes or new practical validations were performed.

### Revised learning roadmap (provisional)

| Milestone | Target |
|---|---|
| SESSION 07 / retention review and lesson 0.15 | December 1, 2026 |
| M0 — Infrastructure and Vagrant | Through December 5, 2026 |
| M1 — IAM fundamentals | December 7–19, 2026 |
| M2 — Active Directory | December 21, 2026 – January 16, 2027 |
| M3 — PowerShell and automation | January 18 – February 6, 2027 |
| M4 — Microsoft Entra ID | February 8–27, 2027 |
| M5 — Governance and auditing | March 1–13, 2027 |
| M6 — IAM operations and career preparation | March 15–20, 2027 |

**2026-11-29 — Schedule adjustment:** Study resumes on December 1, 2026, following a planned break from November 28 through November 30. SESSION 07 will begin with targeted retention review and, if prerequisites and time permit, lesson 0.15 (base VM preparation). The immediate provisional targets are Vagrant box packaging and testing on December 2, CLIENT01 preparation on December 3, isolated network configuration on December 4, and M0 documentation and assessment on December 5. Practical activities remain subject to prerequisite validation; no new assessment scores or technical milestones have been recorded.

 Sundays, Christmas Day and New Year's Day remain free. The revised target completion date is March 20, 2027, subject to lab availability and demonstrated mastery. All roadmap dates are planning targets, not completed milestones. The last validated technical checkpoint remains November 24, 2026.

The box must remain private: a disk image may contain local credential material. No credentials or raw disk images are included in this documentation.

An optional redacted screenshot may be added under `evidence/` after review; none is included yet.

## Author

**Jimmy Santos**

IT Support Technician | Cybersecurity Student

Focused on Identity & Access Management

[LinkedIn](https://www.linkedin.com/in/jimmydsantos/)
