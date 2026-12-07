<#
    Custom Maester tests that verify the tenant matches what
    terraform/identity-zero-trust declares. They run in the scheduled
    .github/workflows/maester.yml job (needs a tenant), alongside Maester's
    built-in EIDSCA / CISA / CIS tests.

    Maester custom tests: https://maester.dev/docs/writing-tests
#>

BeforeDiscovery {
    $script:BreakGlassGroupName = 'CA-Exclude-BreakGlass'
}

Describe 'Zero Trust baseline: Conditional Access' -Tag 'Custom', 'ZeroTrust', 'ConditionalAccess' {

    BeforeAll {
        $script:Policies = @(Invoke-MtGraphRequest -RelativeUri 'identity/conditionalAccess/policies' -ApiVersion v1.0)
        $group = Invoke-MtGraphRequest -RelativeUri "groups?`$filter=displayName eq 'CA-Exclude-BreakGlass'&`$select=id,displayName" -ApiVersion v1.0
        $script:BreakGlassId = @($group)[0].id
        $script:Active = @($script:Policies | Where-Object { $_.state -ne 'disabled' })
    }

    It 'ZT.CA.01: Break-glass exclusion group exists' {
        $script:BreakGlassId | Should -Not -BeNullOrEmpty -Because 'every CA policy must exclude emergency access accounts'
    }

    It 'ZT.CA.02: Every enabled or report-only policy excludes the break-glass group' {
        $missing = $script:Active | Where-Object { $_.conditions.users.excludeGroups -notcontains $script:BreakGlassId }
        $missing.displayName | Should -BeNullOrEmpty -Because 'a misconfigured policy must never lock out the tenant'
    }

    It 'ZT.CA.03: No managed policy is left disabled' {
        $disabled = $script:Policies | Where-Object { $_.state -eq 'disabled' -and $_.displayName -match '^CA\d{3}-' }
        $disabled.displayName | Should -BeNullOrEmpty -Because 'disabled policies give a false sense of coverage'
    }

    It 'ZT.CA.04: Legacy authentication is blocked' {
        $legacy = $script:Active | Where-Object {
            ($_.conditions.clientAppTypes -contains 'exchangeActiveSync' -or $_.conditions.clientAppTypes -contains 'other') -and
            $_.grantControls.builtInControls -contains 'block'
        }
        $legacy | Should -Not -BeNullOrEmpty
    }

    It 'ZT.CA.05: Privileged roles require phishing-resistant authentication strength' {
        $phishResistant = '00000000-0000-0000-0000-000000000004'
        $admins = $script:Active | Where-Object {
            $_.conditions.users.includeRoles -contains '62e90394-69f5-4237-9190-012177145e10' -and
            $_.grantControls.authenticationStrength.id -eq $phishResistant
        }
        $admins | Should -Not -BeNullOrEmpty -Because 'Global Administrator sign-ins must use FIDO2, WHfB or CBA'
    }

    It 'ZT.CA.06: MFA is required for all users' {
        $mfa = $script:Active | Where-Object {
            $_.conditions.users.includeUsers -contains 'All' -and
            $_.conditions.applications.includeApplications -contains 'All' -and
            ($_.grantControls.builtInControls -contains 'mfa' -or $_.grantControls.authenticationStrength)
        }
        $mfa | Should -Not -BeNullOrEmpty
    }
}

Describe 'Zero Trust baseline: privileged access' -Tag 'Custom', 'ZeroTrust', 'PIM' {

    It 'ZT.PIM.01: No permanent (active) Global Administrator assignments except break-glass' {
        $ga = '62e90394-69f5-4237-9190-012177145e10'
        $active = @(Invoke-MtGraphRequest -RelativeUri "roleManagement/directory/roleAssignments?`$filter=roleDefinitionId eq '$ga'&`$expand=principal" -ApiVersion v1.0)
        $members = @(Invoke-MtGraphRequest -RelativeUri "groups?`$filter=displayName eq 'CA-Exclude-BreakGlass'&`$expand=members(`$select=id)" -ApiVersion v1.0)
        $breakGlassIds = @($members.members.id)
        $standing = $active | Where-Object { $breakGlassIds -notcontains $_.principalId }
        $standing.principal.displayName | Should -BeNullOrEmpty -Because 'admins should be eligible through PIM, not permanently assigned'
    }
}
