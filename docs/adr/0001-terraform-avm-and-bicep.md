# ADR 0001: Terraform with Azure Verified Modules as primary IaC; Bicep and ARM as companions

- Status: accepted
- Date: 2026-12-06

## Context

Azure job postings ask for Terraform most often, with Bicep and ARM as frequent alternatives
(see [job-market-analysis.md](../job-market-analysis.md)). Microsoft publishes Azure Verified Modules (AVM)
for both languages, and the Azure Landing Zones accelerator supports both.

## Decision

- Terraform is the primary language and covers the full landing zone, identity and AI workload.
- Bicep implements the management group hierarchy and the hub, the same design as Terraform, so the two
  can be compared directly.
- One hand-written ARM template shows the JSON format Bicep compiles to, validated with arm-ttk.
- Use AVM modules instead of raw resources where a module exists; pin exact versions.
- Separate state per stack; OIDC everywhere.

## Consequences

- Module upgrades arrive through Dependabot PRs and must pass the same CI.
- AVM modules are pre-1.0, so minor version bumps can contain breaking changes; exact pins prevent surprises.
- Validation in CI needs only public registries (registry.terraform.io, mcr.microsoft.com), no subscription.
