# Identity Lifecycle Lab: joiner, mover, leaver from AD to Entra ID

> **Loom walkthrough (5 min):** _link coming soon_

Lab 3 of 5. HR events happen in Active Directory, Entra Cloud Sync carries them to the cloud, and a **dynamic group** grants or removes access on its own. I walked one fake employee, Nina Ruiz, through her whole lifecycle and watched access follow.

## What this proves

| Skill | Evidence |
| --- | --- |
| Joiner, mover, leaver (JML) | One user hired, transferred and offboarded end to end |
| Attribute based access (birthright access) | `DYN-Clinical-Staff` membership driven by department and account status |
| Preventing privilege creep | The mover lost Clinical access automatically when her department changed |
| Hybrid troubleshooting | Cloud Sync provision on demand, export details, the DN gotcha |

## The dynamic group

```
(user.department -eq "Clinical") -and (user.accountEnabled -eq true)
```

Two conditions on purpose: department gives birthright access, and `accountEnabled` means a disabled leaver drops out even before anyone touches their department.

I validated the rule before saving it (Ava Adams in, a cloud user with no department out):

![Rule validation](screenshots/01-dynamic-rule-validation.png)

It filled itself with the 16 Clinical users synced from AD:

![16 members](screenshots/02-dyn-clinical-16-members.png)

## The lifecycle test

| Event | Change in AD | Result in Entra | Group count |
| --- | --- | --- | --- |
| **Joiner** | Nina Ruiz created in OU=Clinical | User created, Department = Clinical | 16 → **17** |
| **Mover** | Department Billing, new title and manager, moved to OU=Billing | User updated, Department = Billing | 17 → **16** |
| **Leaver** | Account disabled (not deleted) | AccountEnabled = False | stays 16 |

![Joiner](screenshots/05-joiner-group-17-members.png)
![Mover](screenshots/07-mover-group-back-to-16.png)
![Leaver](screenshots/09-leaver-disabled-in-entra.png)

Each event is one command with [`Invoke-JmlEvent.ps1`](scripts/Invoke-JmlEvent.ps1) (supports `-WhatIf`):

```powershell
.\scripts\Invoke-JmlEvent.ps1 -EventType Joiner -SamAccountName nruiz -FirstName Nina -LastName Ruiz -Department Clinical -Title "Registered Nurse" -Manager ppatel -UpnSuffix <tenant>.onmicrosoft.com
.\scripts\Invoke-JmlEvent.ps1 -EventType Mover  -SamAccountName nruiz -Department Billing -Title "Billing Specialist" -Manager ddunn
.\scripts\Invoke-JmlEvent.ps1 -EventType Leaver -SamAccountName nruiz
```

## Lessons learned

- **Provision on demand needs the distinguished name, not the username.** Typing `nruiz` returned `ResourceNotFound`. `CN=Nina Ruiz,OU=Clinical,OU=Hospital,DC=lab,DC=local` worked. The DN changes when a mover changes OU, so the script prints the new one.
- **Disable first, delete later.** Leavers are disabled on day one so access can be audited or restored, then deleted after the retention period.
- **The mover is the risky event.** People who change jobs keep old access unless something removes it. Attribute driven groups do that without a ticket.

Builds on [Lab 1](https://github.com/jasonroland-tech/active-directory-lab) (AD) and [Lab 2](https://github.com/jasonroland-tech/hybrid-identity-lab) (Cloud Sync).

## Lakeview Health identity lab series

A mock hospital built step by step. Each lab is its own repo with a short Loom walkthrough.

| # | Lab | Focus |
| --- | --- | --- |
| 1 | [active-directory-lab](https://github.com/jasonroland-tech/active-directory-lab) | Active Directory domain in Azure |
| 2 | [hybrid-identity-lab](https://github.com/jasonroland-tech/hybrid-identity-lab) | AD to Entra ID with Cloud Sync |
| 3 | **identity-lifecycle-jml-lab** (this repo) | Joiner, mover, leaver automation |
| 4 | [entra-conditional-access-lab](https://github.com/jasonroland-tech/entra-conditional-access-lab) | Conditional Access and break glass |
| 5 | [entra-saml-sso-lab](https://github.com/jasonroland-tech/entra-saml-sso-lab) | SAML single sign on |
