<#
.SYNOPSIS
    Generates Azure custom role definition JSON from IAM Analyzer output

.DESCRIPTION
    Takes recommendation output and creates ready-to-deploy custom role definitions

.PARAMETER RecommendationFile
    Path to IAM Analyzer JSON output file

.PARAMETER PrincipalId
    Specific principal ID to generate custom role for

.PARAMETER OutputPath
    Path to save custom role definition (default: current directory)

.EXAMPLE
    .\New-CustomRoleDefinition.ps1 -RecommendationFile ".\IAM-Analysis-20260611.json" -PrincipalId "user-guid"
#>

param (
    [Parameter(Mandatory = $true)]
    [string]$RecommendationFile,
    
    [Parameter(Mandatory = $true)]
    [string]$PrincipalId,
    
    [Parameter(Mandatory = $false)]
    [string]$OutputPath = "."
)

if (-not (Test-Path $RecommendationFile)) {
    Write-Error "Recommendation file not found: $RecommendationFile"
    exit 1
}

Write-Host "Loading recommendations from: $RecommendationFile" -ForegroundColor Cyan

try {
    $analysis = Get-Content $RecommendationFile | ConvertFrom-Json
    
    # Find recommendation for specified principal
    $recommendation = $null
    foreach ($result in $analysis.results) {
        $found = $result.recommendations | Where-Object { $_.PrincipalId -eq $PrincipalId }
        if ($found) {
            $recommendation = $found
            $subscriptionId = $result.subscriptionId
            break
        }
    }
    
    if (-not $recommendation) {
        Write-Error "No recommendation found for principal: $PrincipalId"
        exit 1
    }
    
    Write-Host "Found recommendation for: $($recommendation.PrincipalName)" -ForegroundColor Green
    Write-Host ""
    
    if ($recommendation.RecommendationType -ne 'CustomRole') {
        Write-Warning "This principal has built-in role recommendations. Custom role not needed."
        Write-Host "Recommended roles:"
        $recommendation.RecommendedRoles | ForEach-Object {
            Write-Host "  - $($_.RoleName)"
        }
        exit 0
    }
    
    # Generate custom role definition
    $roleName = "Custom-$($recommendation.PrincipalName.Replace('@', '-').Replace('.', '-'))-$(Get-Date -Format 'yyyyMMdd')"
    
    $customRole = @{
        Name = $roleName
        IsCustom = $true
        Description = "Custom role based on actual usage for $($recommendation.PrincipalName). Generated from IAM Analyzer on $(Get-Date -Format 'yyyy-MM-dd')"
        Actions = $recommendation.ActionsPerformed | Sort-Object
        NotActions = @()
        DataActions = @()
        NotDataActions = @()
        AssignableScopes = @("/subscriptions/$subscriptionId")
    }
    
    $outputFile = Join-Path $OutputPath "CustomRole-$($recommendation.PrincipalName.Split('@')[0])-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
    $customRole | ConvertTo-Json -Depth 10 | Out-File $outputFile -Encoding UTF8
    
    Write-Host "✓ Custom role definition created: $outputFile" -ForegroundColor Green
    Write-Host ""
    Write-Host "Role Details:" -ForegroundColor Yellow
    Write-Host "  Name: $roleName"
    Write-Host "  Actions: $($customRole.Actions.Count)"
    Write-Host "  Scope: /subscriptions/$subscriptionId"
    Write-Host ""
    Write-Host "To create this role in Azure:" -ForegroundColor Cyan
    Write-Host "  New-AzRoleDefinition -InputFile '$outputFile'"
    Write-Host ""
    Write-Host "To assign this role:" -ForegroundColor Cyan
    Write-Host "  New-AzRoleAssignment ``"
    Write-Host "    -ObjectId '$PrincipalId' ``"
    Write-Host "    -RoleDefinitionName '$roleName' ``"
    Write-Host "    -Scope '/subscriptions/$subscriptionId'"
    Write-Host ""
    
    # Display actions for review
    Write-Host "Included Actions:" -ForegroundColor Yellow
    $customRole.Actions | ForEach-Object {
        Write-Host "  - $_"
    }
    
} catch {
    Write-Error "Failed to generate custom role definition: $_"
    exit 1
}
