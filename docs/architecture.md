# Architecture

## Management group hierarchy (CAF / ALZ)

```mermaid
flowchart TD
  root["Tenant Root Group"] --> alz["alz (intermediate root)<br/>MCSB, Allowed locations, ALZ policy baseline"]
  alz --> platform["Platform"]
  alz --> lz["Landing Zones"]
  alz --> sandbox["Sandbox"]
  alz --> decom["Decommissioned"]
  platform --> mgmt["Management<br/>Log Analytics, Sentinel, AMA DCRs"]
  platform --> conn["Connectivity<br/>Hub VNet, Private DNS, Firewall/VPN (reserved)"]
  platform --> ident["Identity"]
  platform --> sec["Security"]
  lz --> corp["Corp<br/>private only, e.g. Foundry workload"]
  lz --> online["Online"]
```

Deployed by [`terraform/platform-landing-zone`](../terraform/platform-landing-zone) (full ALZ library via
`avm-ptn-alz`) or, in a smaller form, [`bicep/management-groups`](../bicep/management-groups).

## Network topology (hub and spoke)

```mermaid
flowchart LR
  subgraph hub["Connectivity subscription: vnet-alz-hub (10.0.0.0/22)"]
    gw["GatewaySubnet /27<br/>(S2S VPN, reserved)"]
    fw["AzureFirewallSubnet /26<br/>(reserved)"]
    pe["snet-private-endpoints /26<br/>Key Vault PE"]
    ss["snet-shared-services /26"]
    dns[("Private DNS zones<br/>vaultcore, blob, file, monitor,<br/>services.ai, openai, cognitiveservices,<br/>search, documents")]
  end
  subgraph spoke["Corp landing zone: vnet-aichat (10.10.0.0/22)"]
    spe["snet-private-endpoints<br/>Foundry, AI Search, Cosmos DB, Storage, Key Vault"]
    agents["snet-agents-egress<br/>delegated: Microsoft.App/environments"]
  end
  onprem["On-premises"] -. "S2S VPN" .-> gw
  spoke <-- "VNet peering" --> hub
  dns --- hub
```

## Delivery pipeline

```mermaid
flowchart LR
  pr["Pull request"] --> ci["ci.yml<br/>fmt, validate, tflint,<br/>bicep build/lint, arm-ttk,<br/>Checkov, PSRule, Pester, actionlint"]
  ci --> main["merge to main"]
  main --> plan["terraform plan / bicep what-if<br/>(OIDC, environment: plan)"]
  plan --> review{"Reviewer approves<br/>environment: production"}
  review --> apply["apply / deploy<br/>(OIDC)"]
  apply --> maester["maester.yml weekly<br/>tenant drift tests"]
```

## Stack dependencies

| Order | Stack | Consumes |
|---|---|---|
| 1 | platform-landing-zone | tenant |
| 2 | connectivity-hub | `log_analytics_workspace_id` |
| 3 | security-baseline | subscription |
| 3 | identity-zero-trust | tenant + subscription |
| 4 | ai-foundry-landing-zone | `hub_vnet_id`, `private_dns_zone_ids`, `log_analytics_workspace_id` |

Stacks are separate state files so a change to Conditional Access cannot touch networking, and each stack
can be granted only the RBAC it needs.
