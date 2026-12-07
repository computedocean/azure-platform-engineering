# Zero Trust mapping

Microsoft's Zero Trust principles are **verify explicitly**, **use least privilege access** and
**assume breach** ([Zero Trust overview](https://learn.microsoft.com/security/zero-trust/zero-trust-overview)).
This table maps each control in the repo to a principle and a pillar.

| Pillar | Control | Principle | Where |
|---|---|---|---|
| Identity | MFA for all users; block legacy auth; block outside allowed countries | Verify explicitly | `terraform/identity-zero-trust/conditional_access.tf` (CA001, CA002, CA006) |
| Identity | Phishing-resistant auth strength + 4-hour sign-in frequency for 11 admin roles | Verify explicitly | CA003 |
| Identity | Block high sign-in risk; force password change on high user risk | Assume breach | CA004, CA005 (Entra ID P2) |
| Identity | MFA for Azure management plane (portal, CLI, ARM) | Verify explicitly | CA007 |
| Identity | Break-glass group excluded from every policy, verified weekly | Assume breach (resilience) | `groups.tf` + `tests/maester` |
| Identity | Report-only rollout by default | Safe change | `var.ca_policy_state` |
| Privileged access | PIM-eligible (not active) Contributor; Owner activation needs MFA, justification, optional approval, 4h max | Least privilege | `pim.tf` |
| Privileged access | No standing Global Admins | Least privilege | Maester `ZT.PIM.01` |
| Workloads / CI | OIDC federation, no secrets; plan vs. production credentials | Least privilege | `docs/oidc-setup.md`, workflows |
| Network | Private endpoints for Key Vault, Storage, Foundry and agent dependencies; public network access disabled | Assume breach | connectivity-hub, ARM, ai-foundry-landing-zone |
| Network | No default outbound internet on subnets; explicit deny-internet-inbound NSG rule | Assume breach | connectivity-hub |
| Network | Central Private DNS owned by platform team | Verify explicitly | connectivity-hub |
| Data | Key Vault RBAC, purge protection, HSM keys with rotation policy | Least privilege / assume breach | connectivity-hub, Bicep |
| Data | Storage: no shared keys, no public blobs, TLS 1.2, infrastructure encryption, soft delete | Assume breach | `arm/secure-storage-account` |
| Infrastructure | Defender for Cloud: CSPM, Servers P2, Storage (malware scanning), Key Vault, ARM, Containers | Assume breach | security-baseline |
| Infrastructure | MCSB + custom Zero Trust guardrail initiative (audit, then deny) | Verify explicitly | security-baseline, Bicep MG policy |
| Visibility | Central Log Analytics + Sentinel; diagnostics on Key Vault/VNet/Foundry | Assume breach | platform-landing-zone |
| AI agents | Agent identities governed like users (CA for agents, sponsors, Identity Protection) | All three | `docs/ai-platform.md` |
