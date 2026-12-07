#Requires -Version 7.2
<#
.SYNOPSIS
    Crypto-agility inventory: classify certificates and Key Vault keys by quantum risk.

.DESCRIPTION
    Microsoft's Quantum Safe Program guidance is "inventory first": know where RSA/ECC
    live, how long they must stay trustworthy, and which can move to post-quantum
    algorithms (ML-KEM / ML-DSA) first. This module produces that inventory.

    Every function is a pure transformation over objects you pass in (X509Certificate2
    or Key Vault key JSON), so results are deterministic and testable offline. Nothing
    here calls Azure; feed it `az keyvault key list` output or a certificate store.

    Risk model (documented in docs/post-quantum/README.md):
      Critical  classical algorithm already weak today (RSA < 2048, SHA-1/MD5 signature)
      High      quantum-vulnerable (RSA/ECC/DSA) and must stay trusted past the planning horizon
      Medium    quantum-vulnerable but expires before the planning horizon
      Low       post-quantum (ML-DSA / SLH-DSA / ML-KEM) or symmetric AES-256
#>

Set-StrictMode -Version Latest

# OIDs from NIST CSOR and RFC drafts for the FIPS 204/205 signature algorithms.
$script:PqcSignatureOids = @{
    '2.16.840.1.101.3.4.3.17' = 'ML-DSA-44'
    '2.16.840.1.101.3.4.3.18' = 'ML-DSA-65'
    '2.16.840.1.101.3.4.3.19' = 'ML-DSA-87'
    '2.16.840.1.101.3.4.3.20' = 'SLH-DSA-SHA2-128s'
    '2.16.840.1.101.3.4.3.21' = 'SLH-DSA-SHA2-128f'
    '2.16.840.1.101.3.4.3.22' = 'SLH-DSA-SHA2-192s'
    '2.16.840.1.101.3.4.3.23' = 'SLH-DSA-SHA2-192f'
    '2.16.840.1.101.3.4.3.24' = 'SLH-DSA-SHA2-256s'
    '2.16.840.1.101.3.4.3.25' = 'SLH-DSA-SHA2-256f'
}

$script:PublicKeyOids = @{
    '1.2.840.113549.1.1.1' = 'RSA'
    '1.2.840.10045.2.1'    = 'ECC'
    '1.2.840.10040.4.1'    = 'DSA'
    '1.3.101.112'          = 'Ed25519'
    '1.3.101.113'          = 'Ed448'
}

$script:WeakSignatureNames = @('sha1RSA', 'sha1ECDSA', 'md5RSA', 'md2RSA', 'sha1DSA')

# Planning horizon: US and French guidance target quantum-safe crypto for high-risk
# systems as early as 2030; Microsoft targets 2029 for its own products.
$script:DefaultHorizon = [datetime]::new(2030, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)

function Get-QuantumRiskRating {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [ValidateSet('RSA', 'ECC', 'DSA', 'Ed25519', 'Ed448', 'ML-DSA', 'SLH-DSA', 'ML-KEM', 'AES', 'Unknown')]
        [string] $Family,
        [int] $KeySize = 0,
        [bool] $WeakSignature = $false,
        [Nullable[datetime]] $NotAfter,
        [datetime] $Horizon = $script:DefaultHorizon
    )

    if ($Family -in 'ML-DSA', 'SLH-DSA', 'ML-KEM') { return 'Low' }
    if ($Family -eq 'AES') { return ($(if ($KeySize -ge 256) { 'Low' } else { 'Medium' })) }
    if ($WeakSignature) { return 'Critical' }
    if ($Family -eq 'RSA' -and $KeySize -gt 0 -and $KeySize -lt 2048) { return 'Critical' }
    if ($Family -eq 'DSA') { return 'Critical' }
    if ($Family -eq 'Unknown') { return 'High' }

    # RSA, ECC, EdDSA: all broken by Shor's algorithm on a cryptographically relevant quantum computer.
    if ($null -eq $NotAfter -or ([datetime]$NotAfter).ToUniversalTime() -ge $Horizon) { return 'High' }
    return 'Medium'
}

function Get-RiskRecommendation {
    param([string] $Risk, [string] $Family)
    switch ($Risk) {
        'Critical' { 'Replace now: weak by classical standards. Reissue with RSA-3072+/ECDSA P-384 and SHA-256+, then plan PQC.' }
        'High' { "Prioritize for PQC migration: $Family must stay trusted past the horizon. Shorten lifetime, automate rotation, pilot ML-DSA / composite certificates (AD CS Phase 1 supports ML-DSA)." }
        'Medium' { 'Let it expire; make sure the replacement is issued through an automated, crypto-agile process.' }
        'Low' { 'Quantum-resistant. Track for algorithm deprecations only.' }
    }
}

function Get-CertificateCryptoProfile {
    <#
    .SYNOPSIS
        Classify one X.509 certificate.
    .EXAMPLE
        Get-ChildItem Cert:\LocalMachine\My | Get-CertificateCryptoProfile
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2] $Certificate,
        [datetime] $Horizon = $script:DefaultHorizon
    )
    process {
        $sigOid = $Certificate.SignatureAlgorithm.Value
        $sigName = $Certificate.SignatureAlgorithm.FriendlyName
        $pkOid = $Certificate.PublicKey.Oid.Value

        if ($script:PqcSignatureOids.ContainsKey($pkOid)) {
            $family = ($script:PqcSignatureOids[$pkOid] -split '-')[0..1] -join '-'
            $algorithm = $script:PqcSignatureOids[$pkOid]
            $keySize = 0
        }
        elseif ($script:PublicKeyOids.ContainsKey($pkOid)) {
            $family = $script:PublicKeyOids[$pkOid]
            $algorithm = $family
            $keySize = switch ($family) {
                'RSA' {
                    $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($Certificate)
                    # Read the modulus instead of .KeySize: RSAOpenSsl overrides KeySize with a
                    # setter only, which PowerShell's adapter reports as write-only on Linux.
                    try { $rsa.ExportParameters($false).Modulus.Length * 8 } finally { if ($rsa) { $rsa.Dispose() } }
                }
                'ECC' {
                    $ec = [System.Security.Cryptography.X509Certificates.ECDsaCertificateExtensions]::GetECDsaPublicKey($Certificate)
                    try {
                        switch ($ec.ExportParameters($false).Q.X.Length) { 32 { 256 } 48 { 384 } 66 { 521 } default { $_ * 8 } }
                    }
                    finally { if ($ec) { $ec.Dispose() } }
                }
                default { 0 }
            }
            if ($family -eq 'RSA') { $algorithm = "RSA-$keySize" }
            if ($family -eq 'ECC') { $algorithm = "ECDSA P-$keySize" }
            if ($family -in 'Ed25519', 'Ed448') { $family = 'ECC' }
        }
        else {
            $family = 'Unknown'; $algorithm = $pkOid; $keySize = 0
        }

        if ($script:PqcSignatureOids.ContainsKey($sigOid)) { $sigName = $script:PqcSignatureOids[$sigOid] }
        $weak = $sigName -in $script:WeakSignatureNames

        $risk = Get-QuantumRiskRating -Family $family -KeySize $keySize -WeakSignature $weak -NotAfter $Certificate.NotAfter -Horizon $Horizon

        [pscustomobject]@{
            PSTypeName         = 'CryptoInventory.Item'
            AssetType          = 'Certificate'
            Name               = $Certificate.Subject
            Id                 = $Certificate.Thumbprint
            Algorithm          = $algorithm
            Family             = $family
            KeySize            = $keySize
            SignatureAlgorithm = $sigName
            NotAfter           = $Certificate.NotAfter.ToUniversalTime()
            QuantumVulnerable  = $family -in 'RSA', 'ECC', 'DSA', 'Unknown'
            Risk               = $risk
            Recommendation     = Get-RiskRecommendation -Risk $risk -Family $family
        }
    }
}

function Get-KeyVaultKeyCryptoProfile {
    <#
    .SYNOPSIS
        Classify Key Vault keys from `az keyvault key show` / Az PowerShell output (offline).
    .EXAMPLE
        az keyvault key list --vault-name kv-alz-hub -o json | ConvertFrom-Json |
            ForEach-Object { az keyvault key show --id $_.kid -o json | ConvertFrom-Json } |
            Get-KeyVaultKeyCryptoProfile
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)] [psobject] $Key,
        [datetime] $Horizon = $script:DefaultHorizon
    )
    process {
        $jwk = if ($Key.PSObject.Properties['key']) { $Key.key } else { $Key }
        $kty = [string]$jwk.kty
        $name = if ($Key.PSObject.Properties['kid']) { $Key.kid } elseif ($jwk.PSObject.Properties['kid']) { $jwk.kid } else { '<unknown>' }

        $family = switch -Regex ($kty) {
            '^RSA' { 'RSA' }
            '^EC' { 'ECC' }
            '^oct' { 'AES' }
            default { 'Unknown' }
        }

        $keySize = 0
        if ($family -eq 'RSA' -and $jwk.PSObject.Properties['n'] -and $jwk.n) {
            # n is base64url; modulus bits = decoded byte length * 8 (leading zero byte trimmed).
            $b64 = ([string]$jwk.n).Replace('-', '+').Replace('_', '/')
            $b64 = $b64.PadRight($b64.Length + ((4 - $b64.Length % 4) % 4), '=')
            $bytes = [Convert]::FromBase64String($b64)
            $len = $bytes.Length
            if ($len -gt 0 -and $bytes[0] -eq 0) { $len-- }
            $keySize = $len * 8
        }
        elseif ($family -eq 'ECC' -and $jwk.PSObject.Properties['crv']) {
            $keySize = switch ([string]$jwk.crv) { 'P-256' { 256 } 'P-256K' { 256 } 'P-384' { 384 } 'P-521' { 521 } default { 0 } }
        }
        elseif ($Key.PSObject.Properties['keySize'] -and $Key.keySize) {
            $keySize = [int]$Key.keySize
        }

        $expires = $null
        if ($Key.PSObject.Properties['attributes'] -and $Key.attributes.PSObject.Properties['expires'] -and $Key.attributes.expires) {
            $expires = ([datetime]$Key.attributes.expires).ToUniversalTime()
        }

        $risk = Get-QuantumRiskRating -Family $family -KeySize $keySize -NotAfter $expires -Horizon $Horizon
        $algorithm = switch ($family) {
            'RSA' { "RSA-$keySize" }
            'ECC' { "EC $($jwk.crv)" }
            'AES' { "AES-$keySize" }
            default { $kty }
        }

        [pscustomobject]@{
            PSTypeName         = 'CryptoInventory.Item'
            AssetType          = 'KeyVaultKey'
            Name               = $name
            Id                 = $name
            Algorithm          = $algorithm
            Family             = $family
            KeySize            = $keySize
            SignatureAlgorithm = $null
            NotAfter           = $expires
            QuantumVulnerable  = $family -in 'RSA', 'ECC', 'Unknown'
            Risk               = $risk
            Recommendation     = Get-RiskRecommendation -Risk $risk -Family $family
        }
    }
}

function ConvertTo-CryptoInventoryReport {
    <#
    .SYNOPSIS
        Summarize inventory items into a stable, sorted report (counts by risk + items).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory, ValueFromPipeline)] [psobject] $Item)
    begin { $items = [System.Collections.Generic.List[psobject]]::new() }
    process { $items.Add($Item) }
    end {
        $order = @{ Critical = 0; High = 1; Medium = 2; Low = 3 }
        $sorted = $items | Sort-Object @{ Expression = { $order[$_.Risk] } }, Name
        [pscustomobject]@{
            GeneratedUtc = [datetime]::UtcNow.ToString('o')
            Total        = $items.Count
            ByRisk       = [ordered]@{
                Critical = @($items | Where-Object Risk -EQ 'Critical').Count
                High     = @($items | Where-Object Risk -EQ 'High').Count
                Medium   = @($items | Where-Object Risk -EQ 'Medium').Count
                Low      = @($items | Where-Object Risk -EQ 'Low').Count
            }
            Items        = @($sorted)
        }
    }
}

Export-ModuleMember -Function Get-QuantumRiskRating, Get-CertificateCryptoProfile, Get-KeyVaultKeyCryptoProfile, ConvertTo-CryptoInventoryReport
