# AI platform: Microsoft Foundry landing zone and agent governance

Microsoft's AI stack has two halves that an Azure platform engineer touches:

1. **Building AI workloads on Azure**: Microsoft Foundry (models, Agent Service, projects) deployed into an
   application landing zone with private networking. That is code in this repo:
   [`terraform/ai-foundry-landing-zone`](../terraform/ai-foundry-landing-zone).
2. **Governing AI agents that act for people**: Microsoft 365 Copilot, Autopilot and Copilot Studio agents,
   which get their own Entra identities and need the same identity, access and monitoring controls as users.
   That is mostly tenant configuration; this page documents the controls and how they map to the rest of the repo.

> Status checked against Microsoft Learn on 2026-12-06. Preview features change often; each row links its source.

## Status at a glance

| Capability | Status | Source |
|---|---|---|
| Microsoft Foundry resource + projects, Terraform (`azurerm`/`azapi`) and AVM pattern module | GA (module is AVM, pre-1.0 versioning) | [Use Terraform to manage Foundry](https://learn.microsoft.com/azure/foundry/how-to/create-resource-terraform), [avm-ptn-aiml-ai-foundry](https://registry.terraform.io/modules/Azure/avm-ptn-aiml-ai-foundry/azurerm/latest) |
| Foundry Agent Service with VNet injection (private networking) | Documented, Bicep/Terraform templates | [Set up private networking for Agent Service](https://learn.microsoft.com/azure/foundry/agents/how-to/virtual-networks) |
| Baseline Foundry chat architecture in an Azure landing zone | Reference architecture | [Azure Architecture Center](https://learn.microsoft.com/azure/architecture/ai-ml/architecture/baseline-microsoft-foundry-landing-zone) |
| Autopilot (persistent cloud agent in Microsoft Copilot) | **Preview**, Frontier program only | [Autopilot overview](https://learn.microsoft.com/copilot/autopilot/overview) |
| Microsoft Entra Agent ID (agent identities, blueprints) | Available to all Entra customers | [What is Entra Agent ID](https://learn.microsoft.com/entra/agent-id/what-is-microsoft-entra-agent-id) |
| Conditional Access for agents | Requires Agent 365 (or M365 E7); agent *user* targeting is **preview** | [Conditional Access for agents](https://learn.microsoft.com/entra/identity/conditional-access/agent-id) |
| Microsoft Agent 365 (registry, Defender/Purview/Intune controls for agents) | Licensed product; per-feature availability table | [Agent 365 service description](https://learn.microsoft.com/office365/servicedescriptions/microsoft-agent-365/microsoft-agent-365) |

## 1. Foundry in an application landing zone (code)

What [`terraform/ai-foundry-landing-zone`](../terraform/ai-foundry-landing-zone) deploys, and why:

| Decision | Implementation | Reason |
|---|---|---|
| Workload owns the Foundry resource, platform owns DNS | Private DNS zone IDs are *inputs* from `connectivity-hub` | Matches Microsoft's landing-zone guidance; the platform team logs and controls name resolution |
| No API keys | `disable_local_auth = true`; access via the **Azure AI User** RBAC role on groups | Keys cannot be scoped, rotated per caller, or tied to Conditional Access |
| No public endpoints | Private endpoints for Foundry, AI Search, Cosmos DB, Storage, Key Vault | Data plane only reachable from the spoke / hub |
| Agent Service runs in *your* network | `network_injections = [{ scenario = "agent", useMicrosoftManagedNetwork = false }]` into a subnet delegated to `Microsoft.App/environments` | Agent egress goes through the hub firewall like every other workload |
| Agent state stays in your tenant | `create_byor = true`: bring-your-own Cosmos DB (threads), AI Search (vector store), Storage (files) | Data residency, CMK, backup and diagnostics under your control |
| Hub-spoke | Spoke VNet with peering (both directions) to the hub | Central egress, DNS and inspection |
| Models are configuration | `model_deployments` defaults to empty | Model names, versions and regional quota change faster than infrastructure code |

**Deployment order matters.** Microsoft notes that Agent Service deployment fails if the dependency DNS records
are not yet resolvable from the spoke, especially when DeployIfNotExists policies create them. Deploy
`connectivity-hub` (DNS zones), then this stack, and verify resolution from the spoke before enabling agents.

The hub already hosts the required zones (`privatelink.services.ai.azure.com`, `privatelink.openai.azure.com`,
`privatelink.cognitiveservices.azure.com`, `privatelink.search.windows.net`, `privatelink.documents.azure.com`,
`privatelink.blob.core.windows.net`, `privatelink.vaultcore.azure.net`).

**Next steps not in code yet** (deliberately, to keep validation free): an Azure API Management AI gateway in
front of model endpoints for token limits and chargeback, and Azure AI Content Safety / prompt shields.

## 2. Governing Copilot agents and Autopilot

Autopilot is a per-user, always-on agent in Microsoft Copilot with its **own Entra identity, mailbox and calendar**.
Some actions use that identity and some use delegated access on behalf of the user. Before it sends, shares,
deletes or changes something, an automated check compares the action to the user's request and asks for
approval when they do not match. It does not expand the data a user can reach. ([source](https://learn.microsoft.com/copilot/autopilot/overview))

From a platform/security point of view that means agents are now **identities to govern**, and the Zero Trust
controls in this repo extend to them:

| Control | User today (this repo) | Agent equivalent |
|---|---|---|
| Inventory | Entra users / groups | Agent 365 registry and Entra Agent ID inventory, including shadow agents surfaced by Defender |
| Least privilege | PIM-eligible groups ([`identity-zero-trust/pim.tf`](../terraform/identity-zero-trust/pim.tf)) | Agent sponsors/owners, scoped permissions, access that expires ([agent governance](https://learn.microsoft.com/entra/id-governance/agent-id-governance-overview)) |
| Conditional Access | CA001-CA007 ([`conditional_access.tf`](../terraform/identity-zero-trust/conditional_access.tf)) | Separate policies targeting agent identities or agent user accounts. Policies targeting "All users" **do not** include agent user accounts, and group include/exclude is not supported for them, so agents need their own policies |
| Risk | Sign-in / user risk policies (CA004/CA005) | Identity Protection for agents ([risky agents](https://learn.microsoft.com/entra/id-protection/concept-risky-agents)) |
| Data protection | Purview labels, DLP | Purview DLP blocking agents from sensitive content (Agent 365 premium) |
| Monitoring | Sentinel on the ALZ workspace | Agent sign-in and audit logs, Defender agent detections ([logs](https://learn.microsoft.com/entra/agent-id/sign-in-audit-logs-agents)) |

### Why agent CA policies are documented here, not coded

Agent targeting in Conditional Access (agent identities, agent users, "agent execution environments") is
partly in preview and needs Agent 365 licensing. The `azuread` Terraform provider does not yet expose every one
of these conditions, so writing them as code would mean either guessing at an unstable schema or committing
something that cannot be validated. The rollout plan instead:

1. Turn on the Agent 365 registry and review which agents exist and who sponsors them.
2. Create agent CA policies in **report-only** (same pattern as CA001-CA007), for example "require compliant
   network for agent user sessions initiated from endpoints".
3. Add Maester custom tests (see [`tests/maester`](../tests/maester)) that assert every CA policy excludes break-glass
   and that no policy is left disabled; extend them to agent policies once the Graph schema is GA.
4. Move to enforced once sign-in logs show no unexpected blocks.
