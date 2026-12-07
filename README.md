# Azure Platform Engineering

[![ci](https://github.com/computedocean/azure-platform-engineering/actions/workflows/ci.yml/badge.svg)](https://github.com/computedocean/azure-platform-engineering/actions/workflows/ci.yml)

An Azure Landing Zone built the way Microsoft's Cloud Adoption Framework describes it, in **Terraform
(Azure Verified Modules)**, **Bicep** and **ARM**, delivered by **GitHub Actions with OIDC**, scanned by
**Checkov** and **PSRule for Azure**, secured with **Zero Trust as code** (Conditional Access, PIM, private
endpoints, Defender for Cloud), verified against the live tenant with **Maester**, extended with a
**Microsoft Foundry** AI landing zone, and prepared for **post-quantum cryptography**.

Every stack validates in CI **without an Azure subscription**. Anything that needs one is marked.

## What this shows

| Area | In this repo |
|---|---|
| Landing zones (CAF/ALZ) | Management group hierarchy + ALZ policy library via `avm-ptn-alz`; management resources (Log Analytics, Sentinel, AMA) via `avm-ptn-alz-management` |
| Networking | Hub-spoke, NSGs, no default outbound, central Private Link DNS (incl. Foundry zones), private-endpoint-only Key Vault |
| Identity / Zero Trust | 7 Conditional Access policies (report-only first, break-glass excluded), phishing-resistant MFA for admins, PIM eligibility and activation policy |
| Security posture | Defender for Cloud plans, MCSB, custom Zero Trust guardrail initiative (audit, then deny) |
| AI platform | Microsoft Foundry + Agent Service in a Corp landing zone: no keys, private endpoints, VNet-injected agents, BYO Cosmos/AI Search/Storage; governance for Copilot agents and Autopilot |
| CI/CD | Lint/validate/plan/what-if, environment-gated apply, OIDC federated credentials, SARIF to code scanning, Dependabot |
| Testing | Pester unit tests, Maester tenant drift tests, arm-ttk, actionlint, PSScriptAnalyzer |
| Post-quantum | Microsoft QSP roadmap with GA vs preview, Key Vault crypto-agility, a tested crypto inventory module |

The selection is driven by real postings: see [job market analysis](docs/job-market-analysis.md) for the
skills employers ask for and where each one lives in the repo.

## Architecture

```mermaid
flowchart TD
  root["Tenant Root"] --> alz["alz intermediate root<br/>ALZ policy, MCSB"]
  alz --> platform["Platform"] & lz["Landing Zones"] & sandbox["Sandbox"] & decom["Decommissioned"]
  platform --> mgmt["Management<br/>Log Analytics + Sentinel"]
  platform --> conn["Connectivity<br/>Hub VNet + Private DNS + Key Vault"]
  platform --> ident["Identity"] & sec["Security"]
  lz --> corp["Corp<br/>Foundry AI workload (spoke)"] & online["Online"]
  conn <-. "peering" .-> corp
```

More diagrams (network, pipeline, stack order): [docs/architecture.md](docs/architecture.md).

## Repository layout

```
terraform/
  platform-landing-zone/    ALZ management groups + policy (avm-ptn-alz), management resources
  connectivity-hub/         hub VNet, NSG, Private Link DNS, private Key Vault (AVM)
  identity-zero-trust/      Conditional Access, break-glass group, PIM (azuread + azurerm)
  security-baseline/        Defender for Cloud, MCSB, Zero Trust guardrail initiative
  ai-foundry-landing-zone/  Microsoft Foundry + Agent Service spoke (avm-ptn-aiml-ai-foundry)
bicep/
  management-groups/        CAF hierarchy + policy assignments (AVM Bicep)
  connectivity/             hub network + Key Vault (AVM Bicep), mirrors the Terraform hub
arm/
  secure-storage-account/   hand-written ARM JSON, Zero Trust storage
scripts/pqc/                crypto inventory PowerShell module + Pester tests
tests/maester/              custom Maester tests for the Zero Trust baseline
.github/workflows/          ci, terraform-deploy, bicep-deploy, maester
docs/                       architecture, zero trust, AI platform, post-quantum, OIDC, ADRs
```

## Validation matrix

| Check | Tool | Needs Azure? |
|---|---|---|
| Terraform format, init, validate (5 stacks) | `terraform` 1.17 | No (`-backend=false`) |
| Terraform lint | `tflint` + azurerm ruleset | No |
| Bicep build, lint (security rules as errors), build-params | `bicep` 0.49 | No |
| ARM template best practices | `arm-ttk` | No |
| IaC security scan | Checkov (Terraform, ARM, GitHub Actions) | No |
| Azure Well-Architected rules on Bicep | PSRule for Azure | No |
| Unit tests for the PQC inventory | Pester 5 | No |
| PowerShell lint | PSScriptAnalyzer | No |
| Workflow lint | actionlint | No |
| `terraform plan` / `apply` | `terraform-deploy.yml` | **Yes** (OIDC, subscription, state account) |
| `az deployment ... what-if` / create | `bicep-deploy.yml` | **Yes** |
| Tenant security tests | `maester.yml` | **Yes** (Entra tenant, Graph read permissions) |

The three workflows that need Azure skip themselves until the repository variables exist, so the repo stays
green for anyone who forks it. Setup: [docs/oidc-setup.md](docs/oidc-setup.md).

## Run it locally

```bash
# Terraform: any stack
cd terraform/connectivity-hub
terraform init -backend=false && terraform validate

# Bicep
bicep build bicep/connectivity/main.bicep --stdout > /dev/null
bicep lint bicep/connectivity/main.bicep

# Security scan
checkov -d . --config-file .checkov.yaml

# Crypto inventory tests
pwsh -c "Invoke-Pester ./scripts/pqc/tests -Output Detailed"
```

To deploy into a lab tenant: create the OIDC identity and variables ([guide](docs/oidc-setup.md)), copy each
`terraform.tfvars.example`, then run the stacks in the order in [docs/architecture.md](docs/architecture.md#stack-dependencies).
Defaults keep cost low (no firewall, no VPN gateway, no model deployments), but Defender plans, Sentinel and
Premium Key Vault do bill.

## Deep dives

- [Zero Trust mapping](docs/zero-trust.md): every control mapped to verify explicitly / least privilege / assume breach
- [AI platform](docs/ai-platform.md): Foundry landing zone, Agent Service networking, Copilot/Autopilot agent governance, GA vs preview
- [Post-quantum readiness](docs/post-quantum/README.md) and [Key Vault guidance](docs/post-quantum/key-vault-guidance.md)
- [OIDC setup](docs/oidc-setup.md)
- [ADR 0001: Terraform AVM + Bicep + ARM](docs/adr/0001-terraform-avm-and-bicep.md)
- [Related open-source tools](docs/related-tools.md)

## Sources

- Azure Landing Zones (Terraform/AVM): <https://azure.github.io/Azure-Landing-Zones/terraform/>
- Azure Verified Modules: <https://azure.github.io/Azure-Verified-Modules/>
- ALZ library: <https://github.com/Azure/Azure-Landing-Zones-Library>
- CAF management groups: <https://learn.microsoft.com/azure/cloud-adoption-framework/ready/landing-zone/design-area/resource-org-management-groups>
- Private endpoint DNS zones: <https://learn.microsoft.com/azure/private-link/private-endpoint-dns>
- Conditional Access templates: <https://learn.microsoft.com/entra/identity/conditional-access/concept-conditional-access-policy-common>
- PIM: <https://learn.microsoft.com/entra/id-governance/privileged-identity-management/pim-configure>
- GitHub Actions OIDC to Azure: <https://learn.microsoft.com/azure/developer/github/connect-from-azure-openid-connect>
- PSRule for Azure: <https://azure.github.io/PSRule.Rules.Azure/>
- Maester: <https://maester.dev>
- Foundry in a landing zone: <https://learn.microsoft.com/azure/architecture/ai-ml/architecture/baseline-microsoft-foundry-landing-zone>
- Microsoft Quantum Safe Program: <https://www.microsoft.com/security/blog/2026/06/30/microsoft-advances-quantum-safe-security-as-the-risk-timeline-shifts/>

## About

Built by [@computedocean](https://github.com/computedocean), a systems administrator moving into Azure
platform engineering. This is a **lab portfolio**: the code is validated in CI and designed to deploy into a lab
tenant, but it is not a production system and has not been run against a customer environment.

Licensed under [MIT](LICENSE).
