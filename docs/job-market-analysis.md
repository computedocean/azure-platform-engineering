# Job market analysis: what Azure cloud/platform roles ask for

**Method.** On 2026-12-06 I searched Indeed for "Azure cloud engineer" (remote), "Azure platform engineer
Terraform" (San Antonio, TX) and "Azure infrastructure engineer landing zone" (remote), then read the full
descriptions of the six most relevant cloud/infrastructure postings. Six is a small sample, so treat the
counts as directional; they match the pattern across the wider result lists.

| # | Role | Employer | Location | Pay (posted) |
|---|---|---|---|---|
| 1 | Cloud Automation Engineer | Leidos | San Antonio, TX (TS/SCI) | $87.1K-$157.5K |
| 2 | Cloud & Server Infrastructure Engineer | The Kinetic Group | Remote | $65.7K-$113.5K |
| 3 | Senior Cloud Solutions Engineer | GDIT | Remote | $153K-$207K |
| 4 | Lead Cloud Engineer | AAMC | Remote (AWS-heavy) | $127.1K-$165K |
| 5 | Senior Cloud Engineer, Ransomware Protection (Azure) | Deltasoft Solutions | Remote | $60-$70/hr |
| 6 | Cloud Security Architect | MicroAgility | Remote, contract | $70-$85/hr |

## Most requested skills (count of the 6 postings)

| Skill | Postings | Covered here |
|---|---|---|
| Infrastructure as Code: **Terraform** (Bicep/ARM named as alternatives) | 4 | Terraform AVM stacks, Bicep, ARM |
| **CI/CD** pipelines (GitHub Actions, Azure DevOps, GitLab) incl. security scanning | 4 | `.github/workflows`, Checkov, PSRule, arm-ttk |
| **Scripting**: PowerShell, Python, Bash | 4 | PowerShell module + Pester; workflow automation |
| **Identity & access** (Entra ID / IAM, least privilege) | 4 | Conditional Access, PIM, OIDC |
| **Cloud security**, Zero Trust, policy as code, CSPM | 4 | Defender for Cloud, MCSB, custom initiative, Maester |
| **Networking**: segmentation, VNets, private connectivity | 3 | Hub-spoke, NSGs, Private Link DNS |
| Landing zones / foundational cloud services / governance | 3 | ALZ via `avm-ptn-alz`, MG hierarchy |
| Monitoring and logging | 3 | Log Analytics, Sentinel, diagnostics |
| Encryption and **key management**, certificates/PKI | 2 | Key Vault HSM + rotation, PQC inventory |
| Compliance frameworks (NIST, CIS, MCSB) | 2 | MCSB assignment, Maester CIS/CISA tests |
| Containers / Kubernetes | 3 | Not yet (see gaps) |
| Backup, DR, ransomware recovery | 2 | Not yet (see gaps) |
| Cost optimization / FinOps | 2 | Not yet (see gaps) |
| Certifications (AZ-104/AZ-400/SC-100, cloud security) | 3 | n/a |

## Skills to repo map

| Hiring manager asks | Look at |
|---|---|
| "Can you build an Azure landing zone?" | [`terraform/platform-landing-zone`](../terraform/platform-landing-zone), [`bicep/management-groups`](../bicep/management-groups) |
| "Terraform modules and Git-based workflows?" | AVM usage across [`terraform/`](../terraform), PR-gated CI, Dependabot |
| "Secure CI/CD?" | OIDC (no secrets), plan/production environment split, SARIF to code scanning |
| "Networking?" | [`terraform/connectivity-hub`](../terraform/connectivity-hub), [`docs/architecture.md`](architecture.md) |
| "Identity and Zero Trust?" | [`terraform/identity-zero-trust`](../terraform/identity-zero-trust), [`docs/zero-trust.md`](zero-trust.md), [`tests/maester`](../tests/maester) |
| "Policy as code / compliance?" | [`terraform/security-baseline`](../terraform/security-baseline), ALZ policy library |
| "AI workloads on Azure?" | [`terraform/ai-foundry-landing-zone`](../terraform/ai-foundry-landing-zone), [`docs/ai-platform.md`](ai-platform.md) |
| "Encryption / PKI / future-proofing?" | [`docs/post-quantum`](post-quantum), [`scripts/pqc`](../scripts/pqc) |

## Gaps (roadmap, deliberately not faked)

- **AKS / Kubernetes**: an AKS spoke (private cluster, Entra workload identity, Azure Policy for AKS) is the
  most-requested item not yet covered.
- **Backup and ransomware recovery**: Recovery Services vault with immutability and multi-user authorization,
  restore testing runbook.
- **FinOps**: budgets and cost alerts as code; tag policy for chargeback.
- **Ansible / configuration management**.
