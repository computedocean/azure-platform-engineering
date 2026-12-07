# Post-quantum cryptography (PQC) readiness

A cryptographically relevant quantum computer would break RSA and elliptic-curve cryptography (Shor's
algorithm). Symmetric crypto (AES-256) and hashes (SHA-2/SHA-3) stay safe at current sizes. Two threats
drive the timeline:

- **Harvest now, decrypt later**: traffic captured today is decrypted later. Affects *key exchange* (TLS).
- **Long-lived trust**: root CAs, code signing and firmware signatures issued today must stay unforgeable
  for their whole lifetime. Affects *signatures* (certificates).

This page separates what is generally available from what is preview or roadmap, and turns Microsoft's
"inventory first" guidance into runnable code.

> Status checked against Microsoft sources on 2026-12-06. Re-check before relying on it.

## Microsoft timeline

| Date | Event | Source |
|---|---|---|
| Aug 2024 | NIST publishes FIPS 203 (ML-KEM), FIPS 204 (ML-DSA), FIPS 205 (SLH-DSA) | [NIST](https://csrc.nist.gov/pubs/fips/203/final) |
| Aug 2025 | Microsoft Quantum Safe Program (QSP) strategy: early adoption by 2029, all products by 2033 | [Microsoft Security blog](https://www.microsoft.com/security/blog/2025/08/20/quantum-safe-security-progress-towards-next-generation-cryptography/) |
| Jun 2026 | QSP accelerated: goal to transition Microsoft products and services to PQC **by 2029**; PQC requirements added to the Secure Future Initiative | [Accelerating the quantum-safe timeline](https://www.microsoft.com/security/blog/2026/06/30/microsoft-advances-quantum-safe-security-as-the-risk-timeline-shifts/) |
| Jun 2026 | US and French guidance point to quantum-safe crypto for some high-risk systems as early as 2030 | same post |

## What you can use today vs. what is coming

| Capability | Status | Source |
|---|---|---|
| ML-KEM and ML-DSA in Windows CNG / SymCrypt | **GA** (Windows 11, Windows Server 2025) | [Windows cryptography and certificate management](https://learn.microsoft.com/windows/security/operating-system-security/system-security/cryptography-certificate-mgmt) |
| Composite ML-DSA/ECDSA signatures, CMS/PKCS#7 support in Windows | Available; depends on Windows version and provider | same page |
| .NET 10 `MLKem`, `MLDsa`, `SlhDsa`, `CompositeMLDsa` types | `MLKem` not experimental; `MLDsa`/`SlhDsa`/`CompositeMLDsa` marked `[Experimental]` (SYSLIB5006) | [What's new in .NET 10](https://learn.microsoft.com/dotnet/core/whats-new/dotnet-10/libraries#cryptography) |
| AD CS issuing **ML-DSA** certificates (CA hierarchy, TLS, code signing, OCSP) | **Available (Phase 1)**; Server 2025 + 2026-05 update; new CA hierarchy required (no in-place migration) | [PQC in AD CS](https://learn.microsoft.com/windows-server/identity/ad-cs/post-quantum-cryptography-overview), [ML-DSA in AD CS](https://learn.microsoft.com/windows-server/identity/ad-cs/ml-dsa-overview) |
| AD CS ML-KEM, composite ML-DSA / ML-KEM | Planned (Phase 2) | same |
| Hybrid ML-KEM key exchange in Schannel TLS | **Insider preview**, disabled by default | [TLS supported groups](https://learn.microsoft.com/windows/win32/secauthn/tls-supported-groups-in-windows-11-24h2-and-later) |
| PQC UEFI Secure Boot | Readiness milestone in Windows 27H2, off by default | [PQC Secure Boot requirements](https://learn.microsoft.com/windows-hardware/manufacture/desktop/pqc-uefi-secure-boot-requirements-windows-devices) |
| **Azure Key Vault / Managed HSM PQC key types** | **Not available.** Key types are RSA, EC and oct-HSM (AES). Microsoft documents 256-bit AES keys as quantum-resistant | [About keys](https://learn.microsoft.com/azure/key-vault/keys/about-keys) |

The honest summary for Azure infrastructure in December 2026: the PQC primitives exist in the OS and
.NET, AD CS can issue ML-DSA certificates, but **Azure's managed key services do not offer PQC asymmetric
keys yet**. What you can do now is become crypto-agile so the switch is a configuration change.

## What this repo does about it

| Action (from Microsoft's "what to do now") | Where |
|---|---|
| **Begin with inventory**: classify every cert and key by algorithm, size, lifetime and quantum risk | [`scripts/pqc/CryptoInventory.psm1`](../../scripts/pqc/CryptoInventory.psm1), tested in CI |
| **Design for change**: keys rotate automatically, so swapping algorithms is a policy edit | Key rotation policy on `cmk-platform` in [`terraform/connectivity-hub`](../../terraform/connectivity-hub/main.tf) and [`bicep/connectivity`](../../bicep/connectivity/main.bicep) |
| **Prefer what is already quantum-resistant**: AES-256 for data at rest, RSA-3072+ / P-384 as the classical floor | Key size 3072 on HSM-backed keys; guidance in [key-vault-guidance.md](key-vault-guidance.md) |
| **Modernize protocols**: TLS 1.2 minimum now, TLS 1.3 where the service allows | `minimumTlsVersion: TLS1_2` in the ARM storage template; MCSB policy audits TLS settings |
| **Shorten trust lifetimes**: key expiry required by policy | "Key Vault keys should have an expiration date" in the Zero Trust guardrail initiative ([`security-baseline`](../../terraform/security-baseline/main.tf)) |

## Running the inventory

```powershell
Import-Module ./scripts/pqc/CryptoInventory.psm1

# Windows certificate store
Get-ChildItem Cert:\LocalMachine\My | Get-CertificateCryptoProfile | Format-Table Name, Algorithm, NotAfter, Risk

# Azure Key Vault keys (read-only; uses your az login)
$keys = az keyvault key list --vault-name <vault> -o json | ConvertFrom-Json |
    ForEach-Object { az keyvault key show --id $_.kid -o json | ConvertFrom-Json }
$keys | Get-KeyVaultKeyCryptoProfile |
    ConvertTo-CryptoInventoryReport | ConvertTo-Json -Depth 5 | Set-Content crypto-inventory.json
```

### Risk model

| Rating | Rule | Action |
|---|---|---|
| Critical | Weak today: RSA < 2048, DSA, SHA-1/MD5 signature | Replace now |
| High | RSA/ECC that must stay trusted past the planning horizon (default 2030-01-01), or has no expiry | First in line for PQC; shorten lifetime, automate rotation, pilot ML-DSA/composite |
| Medium | RSA/ECC that expires before the horizon | Let it expire; issue the replacement through an agile process |
| Low | ML-DSA, SLH-DSA, ML-KEM, AES-256 | Track only |

The horizon is a parameter (`-Horizon`), so the same code supports a stricter internal deadline.

## Related open-source tools

These are other people's projects, linked for reference (not copied into this repo):

- [Microsoft Quantum Safe Program inventory guidance](https://aka.ms/QSP/Inventory)
- [Microsoft crypto-agility guidance](https://aka.ms/QSP/Crypto-Agility)
- AC-Scanner: TLS/SSH PQC scanner that emits a CBOM (AGPL-3.0)
- quantum-safe: an agent skill for migrating codebases to hybrid ML-KEM/ML-DSA (MIT)
