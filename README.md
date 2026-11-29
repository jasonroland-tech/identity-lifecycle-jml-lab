# Identity Lifecycle: Joiner, Mover, Leaver from AD to Entra ID

> **Loom walkthrough (5 min):** _link coming soon_

**Lab 3 of the Lakeview Health identity series.**

**The problem:** at Lakeview Health, access was granted when people were hired and rarely removed. People who changed departments kept their old access (privilege creep), and leavers stayed active in the cloud until someone remembered them. Every change needed a ticket and a person.

**What I built:** HR events happen once, in Active Directory. Cloud Sync carries them to Entra ID ([Lab 2](https://github.com/jasonroland-tech/hybrid-identity-lab)), and a **dynamic group** grants or removes Clinical access on its own based on department and account status. One PowerShell script handles each event.

**Outcome:** I walked one employee, Nina Ruiz, through her whole lifecycle. She got access when hired, lost it when she moved to Billing, and was disabled when she left, all without anyone editing a group.

| | |
| --- | --- |
| **Tools** | Active Directory, Microsoft Entra Cloud Sync, Entra dynamic groups, PowerShell |
| **Skills** | Joiner, mover, leaver (JML), birthright access, preventing privilege creep, hybrid troubleshooting |
| **Time** | About 1 hour |

---

## Architecture

```mermaid
flowchart LR
    HR["HR event"] --> PS["Invoke-JmlEvent.ps1<br/>Joiner / Mover / Leaver<br/>(-WhatIf supported)"]
    PS --> AD["Active Directory<br/>department, title, manager,<br/>enabled / disabled"]
    AD -- "Cloud Sync" --> EN["Entra ID user"]
    EN --> DG{"Dynamic rule<br/>department = Clinical<br/>AND account enabled"}
    DG -- "true" --> IN["Member of DYN-Clinical-Staff"]
    DG -- "false" --> OUT["Removed automatically"]
```

**The rule**

```
(user.department -eq "Clinical") -and (user.accountEnabled -eq true)
```

Two conditions on purpose: department gives birthright access, and `accountEnabled` means a disabled leaver drops out even before anyone touches their department.

---

## Prerequisites

| Need | Details |
| --- | --- |
| Labs 1 and 2 | DC01 with the lab users, and Cloud Sync running |
| License | Microsoft Entra ID P1 or P2 (a trial works) for dynamic groups |
| Role | Groups Administrator or higher to create the dynamic group |
| Software | The ActiveDirectory PowerShell module, already on DC01 |

## Naming conventions

| Item | Pattern | Example |
| --- | --- | --- |
| Dynamic groups | `DYN-<Department>-Staff` | `DYN-Clinical-Staff` |
| Department OUs | Under the synced root OU | `OU=Billing,OU=Hospital` |
| Leaver description | `Disabled <date> (leaver)` | Added by the script so audits show when and why |

---

## How it works

### 1. Validate the rule before saving it
Entra's rule validation shows Ava Adams (a Clinical nurse) **in** and a cloud user with no department **out**, so the rule does what it says before it touches anyone.

<img src="screenshots/01-dynamic-rule-validation.png" width="850" alt="Dynamic rule validation showing who matches">

### 2. The group fills itself
`DYN-Clinical-Staff` populated with the 16 Clinical users synced from AD. Nobody added them.

<img src="screenshots/02-dyn-clinical-16-members.png" width="850" alt="DYN-Clinical-Staff with 16 members">

### 3. Joiner: Nina is hired into Clinical
One command creates Nina in `OU=Clinical`. Provision on demand pushes her to Entra right away, and the group grows from 16 to **17**.

<img src="screenshots/03-joiner-provision-on-demand.png" width="850" alt="Provision on demand succeeded for Nina Ruiz">

<img src="screenshots/04-joiner-created-in-entra.png" width="850" alt="Nina Ruiz created in Entra with Department Clinical">

<img src="screenshots/05-joiner-group-17-members.png" width="850" alt="DYN-Clinical-Staff now has 17 members">

### 4. Mover: Nina transfers to Billing
Her department, title and manager change and she moves to `OU=Billing`. Entra updates her, the rule no longer matches, and she **loses Clinical access automatically**. The group drops back to 16.

<img src="screenshots/06-mover-department-billing.png" width="850" alt="Nina's department updated to Billing in Entra">

<img src="screenshots/07-mover-group-back-to-16.png" width="850" alt="DYN-Clinical-Staff back to 16 members">

### 5. Leaver: Nina leaves
Her account is **disabled, not deleted**, so access can be audited or restored. Entra shows `AccountEnabled = False`, and the second rule condition keeps her out of birthright groups.

<img src="screenshots/08-leaver-accountenabled-false.png" width="850" alt="AD account disabled">

<img src="screenshots/09-leaver-disabled-in-entra.png" width="850" alt="Nina disabled in Entra">

---

## Results

| Event | Change in AD | Result in Entra | Group count | Result |
| --- | --- | --- | --- | --- |
| **Joiner** | Nina created in OU=Clinical | User created, Department = Clinical | 16 → **17** | ✅ |
| **Mover** | Department Billing, new title and manager, moved OU | User updated, Department = Billing | 17 → **16** | ✅ |
| **Leaver** | Account disabled (not deleted) | AccountEnabled = False | stays 16 | ✅ |

Each event is one command with [`Invoke-JmlEvent.ps1`](scripts/Invoke-JmlEvent.ps1):

```powershell
.\scripts\Invoke-JmlEvent.ps1 -EventType Joiner -SamAccountName nruiz -FirstName Nina -LastName Ruiz -Department Clinical -Title "Registered Nurse" -Manager ppatel -UpnSuffix <tenant>.onmicrosoft.com
.\scripts\Invoke-JmlEvent.ps1 -EventType Mover  -SamAccountName nruiz -Department Billing -Title "Billing Specialist" -Manager ddunn
.\scripts\Invoke-JmlEvent.ps1 -EventType Leaver -SamAccountName nruiz
```

---

## Verification checklist

- [x] Dynamic rule validated against real users before saving
- [x] Group filled itself from the rule
- [x] Joiner: Nina created in AD, synced, and added to `DYN-Clinical-Staff` automatically (16 to 17)
- [x] Mover: department change moved her out of the Clinical group automatically (17 to 16)
- [x] Leaver: account disabled, not deleted, and AccountEnabled = False in Entra
- [x] Every event previewed with `-WhatIf` first

---

## Troubleshooting and lessons learned

- **Provision on demand needs the distinguished name, not the username.** Typing `nruiz` returned `ResourceNotFound`. `CN=Nina Ruiz,OU=Clinical,OU=Hospital,DC=lab,DC=local` worked. The DN changes when a mover changes OU, so the script prints the new one.
- **Disable first, delete later.** Leavers are disabled on day one so access can be audited or restored, then deleted after the retention period.
- **The mover is the risky event.** People who change jobs keep old access unless something removes it. Attribute driven groups do that without a ticket.

---

## Cleanup

Keep `DYN-Clinical-Staff`, since Lab 5 assigns the SAML app to it. To remove the test user after the retention period:

```powershell
# Deleting in AD removes her from Entra on the next sync
Remove-ADUser -Identity nruiz -Confirm
```

## What I'd do in production

- **Drive JML from the HR system** (Workday, SuccessFactors) with inbound provisioning instead of a script, so HR is the trigger.
- **Use Entra lifecycle workflows** for leaver tasks like revoking sessions and removing licenses on the last day.
- **Pair birthright groups with access reviews** ([Lab 9](https://github.com/jasonroland-tech/entra-pim-access-reviews-lab)) for anything granted outside the rules.
- **Alert on movers into sensitive departments** so a human double checks.

More detail: [build log](docs/build-log.md).

---

## Lakeview Health identity lab series

| # | Lab | Focus |
| --- | --- | --- |
| 1 | [active-directory-lab](https://github.com/jasonroland-tech/active-directory-lab) | Active Directory domain in Azure |
| 2 | [hybrid-identity-lab](https://github.com/jasonroland-tech/hybrid-identity-lab) | AD to Entra ID with Cloud Sync |
| 3 | **identity-lifecycle-jml-lab** (this repo) | Joiner, mover, leaver automation |
| 4 | [entra-conditional-access-lab](https://github.com/jasonroland-tech/entra-conditional-access-lab) | Conditional Access and break glass |
| 5 | [entra-saml-sso-lab](https://github.com/jasonroland-tech/entra-saml-sso-lab) | SAML single sign on |
| 6 | [okta-terraform-iac](https://github.com/jasonroland-tech/okta-terraform-iac) | Okta managed as code with Terraform |
| 7 | [okta-aws-identity-center](https://github.com/jasonroland-tech/okta-aws-identity-center) | Okta SSO and SCIM into AWS |
| 8 | [azure-rbac-policy-lab](https://github.com/jasonroland-tech/azure-rbac-policy-lab) | Azure RBAC, custom roles and Policy |
| 9 | [entra-pim-access-reviews-lab](https://github.com/jasonroland-tech/entra-pim-access-reviews-lab) | Just in time access and access reviews |
| 10 | [okta-identity-audit](https://github.com/jasonroland-tech/okta-identity-audit) | Okta identity audit with Python |
| 11 | [entra-workload-identities-lab](https://github.com/jasonroland-tech/entra-workload-identities-lab) | App registrations, managed identity and consent |
| 12 | [salesforce-access-automation](https://github.com/jasonroland-tech/salesforce-access-automation) | Salesforce provisioning with Okta Workflows (real work) |
| 13 | [okta-wordpress-oidc-migration](https://github.com/jasonroland-tech/okta-wordpress-oidc-migration) | WordPress SSO moved from SAML to OIDC (real work) |
| 14 | [okta-sendgrid-saml-sso](https://github.com/jasonroland-tech/okta-sendgrid-saml-sso) | SendGrid SSO with Okta SAML (real work) |

All names and data are fictional; tenant details are redacted.
