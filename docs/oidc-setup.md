# GitHub Actions to Azure with OIDC (no secrets)

CI authenticates to Azure with **workload identity federation**: GitHub issues a short-lived OIDC token for
each job, Entra ID trusts tokens from this repository's specific branch/environment, and returns an Azure
access token. There is no client secret or certificate to store, leak or rotate.

Reference: [Use GitHub Actions with OpenID Connect](https://learn.microsoft.com/azure/developer/github/connect-from-azure-openid-connect),
[Workload identity federation](https://learn.microsoft.com/entra/workload-id/workload-identity-federation).

> Everything below **requires an Azure subscription and tenant**. The `ci` workflow does not; the deploy
> and Maester workflows are skipped until the repository variables exist.

## 1. Create the deployment identity

A user-assigned managed identity keeps the identity inside Azure RBAC and avoids app registration sprawl.

```bash
RG=rg-github-oidc
LOC=southcentralus
REPO=computedocean/azure-platform-engineering

az group create -n $RG -l $LOC
az identity create -g $RG -n id-github-alz -l $LOC
CLIENT_ID=$(az identity show -g $RG -n id-github-alz --query clientId -o tsv)
PRINCIPAL_ID=$(az identity show -g $RG -n id-github-alz --query principalId -o tsv)
```

## 2. Federate it with this repository

One credential per trust boundary. Pull-request jobs only plan; only the protected `production`
environment can apply.

```bash
# Plans (environment: plan)
az identity federated-credential create -g $RG --identity-name id-github-alz -n gh-plan \
  --issuer https://token.actions.githubusercontent.com \
  --subject "repo:${REPO}:environment:plan" \
  --audiences api://AzureADTokenExchange

# Applies (environment: production, with required reviewers)
az identity federated-credential create -g $RG --identity-name id-github-alz -n gh-production \
  --issuer https://token.actions.githubusercontent.com \
  --subject "repo:${REPO}:environment:production" \
  --audiences api://AzureADTokenExchange
```

## 3. Grant least-privilege RBAC

| Stack | Scope | Role |
|---|---|---|
| platform-landing-zone | Tenant root or parent management group | Owner (the ALZ module creates management groups, policy and role assignments) |
| connectivity-hub, ai-foundry-landing-zone | Target subscription | Contributor + Role Based Access Control Administrator (constrained to Key Vault / AI roles via [ABAC conditions](https://learn.microsoft.com/azure/role-based-access-control/delegate-role-assignments-portal)) |
| security-baseline | Target subscription | Security Admin + Resource Policy Contributor |
| identity-zero-trust | Entra ID | Graph application permissions `Policy.ReadWrite.ConditionalAccess`, `Policy.Read.All`, `Group.ReadWrite.All`, `RoleManagement.ReadWrite.Directory` (use a separate identity) |
| Terraform state | State storage account | Storage Blob Data Contributor (state uses Entra auth; storage keys are disabled) |

## 4. Repository variables (not secrets)

| Variable | Example |
|---|---|
| `AZURE_CLIENT_ID` | `$CLIENT_ID` |
| `AZURE_TENANT_ID` | `az account show --query tenantId -o tsv` |
| `AZURE_SUBSCRIPTION_ID` | default subscription for the job |
| `AZURE_PARENT_MANAGEMENT_GROUP_ID` | tenant root group ID or a lab management group |
| `TFSTATE_RESOURCE_GROUP`, `TFSTATE_STORAGE_ACCOUNT` | state backend |
| `TFVARS_<stack>` (environment variable) | contents of that stack's `terraform.tfvars` (identifiers only) |
| `MAESTER_CLIENT_ID` | app registration used by the Maester workflow |

IDs are identifiers, not credentials: knowing a client ID does not let anyone get a token, because Entra only
honors tokens whose `sub` claim matches the federated credential.

## 5. Protect the `production` environment

Settings, Environments, `production`: required reviewers, and deployment branches limited to `main`.
