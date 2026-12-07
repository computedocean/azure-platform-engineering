# Azure Key Vault guidance for crypto-agility

Azure Key Vault and Managed HSM do not offer post-quantum asymmetric key types as of December 2026
([About keys](https://learn.microsoft.com/azure/key-vault/keys/about-keys)). These practices make the
eventual switch cheap.

## Key choices today

| Use | Recommended | Why |
|---|---|---|
| Customer-managed keys for data at rest (wrap/unwrap) | RSA-HSM 3072 (vault Premium) or AES-256 oct-HSM (Managed HSM) | AES-256 is documented by Microsoft as quantum-resistant; RSA-3072 matches CNSA 2.0's classical floor during transition |
| Signing | EC-HSM P-384 or RSA-HSM 3072+ | Strongest classical options; plan ML-DSA via AD CS / application libraries where PQC signatures are needed now |
| Secrets (connection strings, API keys) | Avoid where possible: use managed identities and Entra auth | No secret, nothing to harvest |

## Practices encoded in this repo

1. **RBAC data plane, no access policies** (`legacy_access_policies_enabled = false`). Least privilege per key.
2. **Private endpoint only, firewall default deny, no trusted-services bypass.** Keys are not reachable from the internet.
3. **Purge protection and 90-day soft delete.** Ransomware and insider deletion become recoverable.
4. **Rotation policy on every key**: rotate 30 days before expiry, expire after 1 year, notify at 45 days.
   Consumers reference the *versionless* key URI, so a rotation, or later an algorithm change, does not
   touch application config. This is the core of crypto-agility.
5. **Key expiry enforced by Azure Policy** (Zero Trust guardrail initiative).
6. **Diagnostics to the central Log Analytics workspace** so key use is auditable in Sentinel.
7. **HSM platform**: Premium vault keys on HSM Platform 2 are FIPS 140-3 Level 3
   ([compliance table](https://learn.microsoft.com/azure/key-vault/keys/about-keys#compliance)).

## Migration playbook when PQC key types arrive

1. Run `Get-KeyVaultKeyCryptoProfile` to list every key, its family and expiry.
2. Start with **High** rated keys (long-lived signing, no expiry).
3. Change the `key_type` / `kty` in IaC, let the rotation policy produce a new version, and validate consumers.
4. Keep the classical key version enabled for verification-only until all relying parties accept the new algorithm
   (or use composite signatures where supported).
