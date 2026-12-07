#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..' 'CryptoInventory.psm1') -Force
    $script:Horizon = [datetime]::new(2030, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    $script:Disposables = [System.Collections.Generic.List[System.IDisposable]]::new()

    function New-TestCertificate {
        param(
            [ValidateSet('RSA', 'ECDSA')] [string] $Kind,
            [int] $Size,
            [datetime] $NotAfter
        )
        $notBefore = [datetimeoffset]::new(2025, 1, 1, 0, 0, 0, [timespan]::Zero)
        $notAfterOffset = [datetimeoffset]::new($NotAfter, [timespan]::Zero)
        if ($Kind -eq 'RSA') {
            $key = [System.Security.Cryptography.RSA]::Create($Size)
            $req = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
                "CN=test-rsa-$Size", $key, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
        }
        else {
            $curve = if ($Size -eq 384) { [System.Security.Cryptography.ECCurve+NamedCurves]::nistP384 } else { [System.Security.Cryptography.ECCurve+NamedCurves]::nistP256 }
            $key = [System.Security.Cryptography.ECDsa]::Create($curve)
            $req = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new("CN=test-ecdsa-$Size", $key, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
        }
        $cert = $req.CreateSelfSigned($notBefore, $notAfterOffset)
        $script:Disposables.Add($key)
        $script:Disposables.Add($cert)
        $cert
    }
}

AfterAll {
    foreach ($d in $script:Disposables) { $d.Dispose() }
    Remove-Module CryptoInventory -Force -ErrorAction SilentlyContinue
}

Describe 'Get-QuantumRiskRating' {
    It 'rates post-quantum families Low' -ForEach @('ML-DSA', 'SLH-DSA', 'ML-KEM') {
        Get-QuantumRiskRating -Family $_ | Should -Be 'Low'
    }
    It 'rates AES-256 Low and AES-128 Medium' {
        Get-QuantumRiskRating -Family AES -KeySize 256 | Should -Be 'Low'
        Get-QuantumRiskRating -Family AES -KeySize 128 | Should -Be 'Medium'
    }
    It 'rates RSA-1024 Critical regardless of expiry' {
        Get-QuantumRiskRating -Family RSA -KeySize 1024 -NotAfter ([datetime]'2026-01-01') -Horizon $script:Horizon | Should -Be 'Critical'
    }
    It 'rates a weak signature Critical' {
        Get-QuantumRiskRating -Family RSA -KeySize 4096 -WeakSignature $true -NotAfter ([datetime]'2026-01-01') -Horizon $script:Horizon | Should -Be 'Critical'
    }
    It 'rates RSA past the horizon High and before it Medium' {
        Get-QuantumRiskRating -Family RSA -KeySize 3072 -NotAfter ([datetime]'2035-01-01') -Horizon $script:Horizon | Should -Be 'High'
        Get-QuantumRiskRating -Family RSA -KeySize 3072 -NotAfter ([datetime]'2027-06-01') -Horizon $script:Horizon | Should -Be 'Medium'
    }
    It 'treats a missing expiry as High (no end date means trusted forever)' {
        Get-QuantumRiskRating -Family ECC -KeySize 256 -NotAfter $null -Horizon $script:Horizon | Should -Be 'High'
    }
}

Describe 'Get-CertificateCryptoProfile' {
    It 'classifies a long-lived RSA-3072 certificate as quantum-vulnerable High' {
        $c = New-TestCertificate -Kind RSA -Size 3072 -NotAfter ([datetime]'2035-01-01')
        $p = $c | Get-CertificateCryptoProfile -Horizon $script:Horizon
        $p.Family | Should -Be 'RSA'
        $p.Algorithm | Should -Be 'RSA-3072'
        $p.KeySize | Should -Be 3072
        $p.QuantumVulnerable | Should -BeTrue
        $p.Risk | Should -Be 'High'
        $p.SignatureAlgorithm | Should -Be 'sha256RSA'
    }
    It 'classifies a short-lived ECDSA P-256 certificate as Medium' {
        $c = New-TestCertificate -Kind ECDSA -Size 256 -NotAfter ([datetime]'2027-01-01')
        $p = Get-CertificateCryptoProfile -Certificate $c -Horizon $script:Horizon
        $p.Algorithm | Should -Be 'ECDSA P-256'
        $p.Risk | Should -Be 'Medium'
    }
    It 'flags SHA-1 signatures as Critical' {
        # Modern .NET/OpenSSL refuse to *create* SHA-1 signatures, so this one is a
        # committed public certificate fixture (no private key), generated with
        # openssl req -x509 -sha1 -newkey rsa:2048.
        $path = Join-Path $PSScriptRoot 'fixtures' 'rsa2048-sha1.cer'
        $c = [System.Security.Cryptography.X509Certificates.X509CertificateLoader]::LoadCertificateFromFile($path)
        $script:Disposables.Add($c)
        $p = Get-CertificateCryptoProfile -Certificate $c -Horizon $script:Horizon
        $p.SignatureAlgorithm | Should -Be 'sha1RSA'
        $p.Risk | Should -Be 'Critical'
    }
    It 'returns UTC expiry for deterministic reports' {
        $c = New-TestCertificate -Kind RSA -Size 2048 -NotAfter ([datetime]'2028-03-01')
        (Get-CertificateCryptoProfile -Certificate $c).NotAfter.Kind | Should -Be 'Utc'
    }
}

Describe 'Get-KeyVaultKeyCryptoProfile' {
    BeforeAll {
        $fixtures = Get-Content (Join-Path $PSScriptRoot 'fixtures' 'keyvault-keys.json') -Raw | ConvertFrom-Json
        $script:Profiles = $fixtures | Get-KeyVaultKeyCryptoProfile -Horizon $script:Horizon
    }
    It 'derives RSA modulus size from the JWK n value' {
        ($script:Profiles | Where-Object Name -Like '*cmk-platform*').KeySize | Should -Be 3072
    }
    It 'maps EC curves to sizes' {
        ($script:Profiles | Where-Object Name -Like '*signing-ec*').Algorithm | Should -Be 'EC P-384'
    }
    It 'rates AES-256 (oct-HSM) keys Low' {
        ($script:Profiles | Where-Object Name -Like '*aes*').Risk | Should -Be 'Low'
    }
    It 'rates RSA keys with no expiry High' {
        ($script:Profiles | Where-Object Name -Like '*legacy-rsa*').Risk | Should -Be 'High'
    }
}

Describe 'ConvertTo-CryptoInventoryReport' {
    It 'counts by risk and sorts Critical first' {
        $items = @(
            [pscustomobject]@{ Name = 'b'; Risk = 'Low' }
            [pscustomobject]@{ Name = 'a'; Risk = 'Critical' }
            [pscustomobject]@{ Name = 'c'; Risk = 'High' }
        )
        $r = $items | ConvertTo-CryptoInventoryReport
        $r.Total | Should -Be 3
        $r.ByRisk.Critical | Should -Be 1
        $r.Items[0].Name | Should -Be 'a'
        $r.Items[-1].Name | Should -Be 'b'
    }
}
