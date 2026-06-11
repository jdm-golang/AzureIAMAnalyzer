<#
.SYNOPSIS
    Local test script for Azure IAM Analyzer

.DESCRIPTION
    Simulates Azure Function execution locally for testing and development
    Requires Azure PowerShell modules and appropriate RBAC permissions

.PARAMETER SubscriptionIds
    Array of subscription IDs to analyze (or single ID as string)

.PARAMETER AnalysisWindowDays
    Number of days to look back in activity logs (default: 90)

.PARAMETER LogAnalyticsWorkspaceId
    Optional Log Analytics workspace ID for querying activity logs

.EXAMPLE
    .\Test-LocalRun.ps1 -SubscriptionIds "12345678-1234-1234-1234-123456789012" -AnalysisWindowDays 30

.EXAMPLE
    .\Test-LocalRun.ps1 -SubscriptionIds @("sub1-guid", "sub2-guid") -LogAnalyticsWorkspaceId "workspace-guid"
#>

param (
    [Parameter(Mandatory = $true)]
    [object]$SubscriptionIds,
    
    [Parameter(Mandatory = $false)]
    [int]$AnalysisWindowDays = 90,
    
    [Parameter(Mandatory = $false)]
    [string]$LogAnalyticsWorkspaceId = $null,
    
    [Parameter(Mandatory = $false)]
    [switch]$EnableAIEnhancements,
    
    [Parameter(Mandatory = $false)]
    [switch]$IncludePatternAnalysis,
    
    [Parameter(Mandatory = $false)]
    [switch]$IncludeExecutiveSummary
)

# Import modules
$modulePath = Join-Path $PSScriptRoot 'Modules'
Import-Module (Join-Path $modulePath 'RoleAssignments.psm1') -Force
Import-Module (Join-Path $modulePath 'ActivityLogAnalyzer.psm1') -Force
Import-Module (Join-Path $modulePath 'RoleRecommendations.psm1') -Force
Import-Module (Join-Path $modulePath 'OpenAIEnhancements.psm1') -Force

Write-Host "=== Azure IAM Analyzer - Local Test ===" -ForegroundColor Cyan
Write-Host ""

# Ensure subscriptionIds is an array
if ($SubscriptionIds -is [string]) {
    $SubscriptionIds = @($SubscriptionIds)
}

Write-Host "Configuration:" -ForegroundColor Yellow
Write-Host "  Subscriptions: $($SubscriptionIds.Count)"
Write-Host "  Analysis Window: $AnalysisWindowDays days"
Write-Host "  Log Analytics: $(if ($LogAnalyticsWorkspaceId) { $LogAnalyticsWorkspaceId } else { 'Not configured (will use Activity Log API)' })"
Write-Host "  AI Enhancements: $(if ($EnableAIEnhancements) { 'Enabled' } else { 'Disabled' })"
if ($EnableAIEnhancements) {
    Write-Host "    - Pattern Analysis: $(if ($IncludePatternAnalysis) { 'Yes' } else { 'No' })"
    Write-Host "    - Executive Summary: $(if ($IncludeExecutiveSummary) { 'Yes' } else { 'No' })"
}
Write-Host ""

# Check if logged in to Azure
try {
    $context = Get-AzContext -ErrorAction Stop
    if (-not $context) {
        throw "Not authenticated"
    }
    Write-Host "Authenticated as: $($context.Account.Id)" -ForegroundColor Green
    Write-Host ""
} catch {
    Write-Error "Please run 'Connect-AzAccount' first"
    exit 1
}

$results = @()

foreach ($subId in $SubscriptionIds) {
    Write-Host "================================" -ForegroundColor Cyan
    Write-Host "Processing: $subId" -ForegroundColor Cyan
    Write-Host "================================" -ForegroundColor Cyan
    Write-Host ""
    
    try {
        # Set context
        Set-AzContext -SubscriptionId $subId -ErrorAction Stop | Out-Null
        
        # Step 1: Get privileged role assignments
        Write-Host "[1/3] Retrieving privileged role assignments..." -ForegroundColor Yellow
        $privilegedAssignments = Get-PrivilegedRoleAssignments -SubscriptionId $subId
        
        if ($privilegedAssignments.Count -eq 0) {
            Write-Host "  ✓ No privileged role assignments found" -ForegroundColor Green
            Write-Host ""
            continue
        }
        
        Write-Host "  ✓ Found $($privilegedAssignments.Count) privileged identities" -ForegroundColor Green
        Write-Host ""
        
        # Step 2: Get activity log data
        Write-Host "[2/3] Querying activity logs (${AnalysisWindowDays} days)..." -ForegroundColor Yellow
        $activityData = Get-ActivityLogData `
            -SubscriptionId $subId `
            -DaysBack $AnalysisWindowDays `
            -LogAnalyticsWorkspaceId $LogAnalyticsWorkspaceId
        
        Write-Host "  ✓ Retrieved $($activityData.Count) activity records" -ForegroundColor Green
        Write-Host ""
        
        # Step 3: Generate recommendations
        Write-Host "[3/3] Generating role recommendations..." -ForegroundColor Yellow
        $recommendations = Get-RoleRecommendations `
            -PrivilegedAssignments $privilegedAssignments `
            -ActivityData $activityData `
            -SubscriptionId $subId
        
        Write-Host "  ✓ Generated $($recommendations.Count) recommendations" -ForegroundColor Green
        Write-Host ""
        
        $results += @{
            subscriptionId = $subId
            analysisDate = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
            analysisWindowDays = $AnalysisWindowDays
            privilegedIdentitiesCount = $privilegedAssignments.Count
            recommendations = $recommendations
        }
        
    } catch {
        Write-Error "Failed to process subscription ${subId}: $_"
        Write-Host ""
    }
}

# Display summary
Write-Host "================================" -ForegroundColor Cyan
Write-Host "Analysis Complete" -ForegroundColor Cyan
Write-Host "================================" -ForegroundColor Cyan
Write-Host ""

$output = @{
    status = "success"
    analyzedSubscriptions = $SubscriptionIds.Count
    results = $results
}

# Add AI enhancements if requested
if ($EnableAIEnhancements) {
    Write-Host "Applying AI enhancements..." -ForegroundColor Cyan
    Write-Host ""
    
    $output = Add-AIEnhancements `
        -AnalysisResults $output `
        -IncludePatternAnalysis:$IncludePatternAnalysis `
        -IncludeExecutiveSummary:$IncludeExecutiveSummary
    
    Write-Host ""
}

# Save to file
$outputFile = "IAM-Analysis-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
$output | ConvertTo-Json -Depth 10 | Out-File $outputFile -Encoding UTF8

Write-Host "✓ Results saved to: $outputFile" -ForegroundColor Green
Write-Host ""

# Display summary stats
foreach ($result in $results) {
    Write-Host "Subscription: $($result.subscriptionId)" -ForegroundColor Yellow
    Write-Host "  Privileged Identities: $($result.privilegedIdentitiesCount)"
    
    $noActivityCount = ($result.recommendations | Where-Object { -not $_.ActivityFound }).Count
    $replaceCount = ($result.recommendations | Where-Object { $_.RecommendationType -eq 'Replace' }).Count
    $customCount = ($result.recommendations | Where-Object { $_.RecommendationType -eq 'CustomRole' }).Count
    
    Write-Host "  No Activity Detected: $noActivityCount"
    Write-Host "  Replace with Granular Roles: $replaceCount"
    Write-Host "  Custom Role Needed: $customCount"
    Write-Host ""
}

Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. Review recommendations in $outputFile"
Write-Host "  2. Validate suggested role changes"
Write-Host "  3. Implement changes using Azure Portal or PowerShell"
Write-Host ""
