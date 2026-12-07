# Maester tests

[Maester](https://maester.dev) is a PowerShell/Pester test framework for Microsoft Entra and Microsoft 365
security configuration. Two layers run here:

| Layer | What | Where |
|---|---|---|
| Built-in | EIDSCA, CISA SCuBA and CIS Microsoft 365 checks that ship with Maester | `maester365/maester-action` |
| Custom | Asserts the tenant matches `terraform/identity-zero-trust`: break-glass excluded from every CA policy, legacy auth blocked, phishing-resistant MFA for admins, no standing Global Admins | [`Custom/ZeroTrustBaseline.Tests.ps1`](Custom/ZeroTrustBaseline.Tests.ps1) |

This closes the loop on Conditional Access as code: Terraform declares the policy, Maester proves the live
tenant still matches, weekly, and catches drift made in the portal.

**Needs a tenant.** The workflow ([`.github/workflows/maester.yml`](../../.github/workflows/maester.yml)) logs in with
an OIDC federated credential on an app registration that has read-only Graph application permissions
(`Policy.Read.All`, `Directory.Read.All`, `RoleManagement.Read.Directory`, `Reports.Read.All`, and the others
listed in the [Maester GitHub Actions guide](https://maester.dev/docs/monitoring/github)). It is skipped when
`MAESTER_CLIENT_ID` is not set, so forks stay green.

Replace the placeholder group ID in [`maester-config.json`](maester-config.json) with the break-glass group's
object ID (the `break_glass_group_object_id` Terraform output).
