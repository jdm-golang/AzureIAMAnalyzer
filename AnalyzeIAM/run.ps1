using namespace System.Net

param($Request, $TriggerMetadata)

# Import modules
Import-Module (Join-Path $PSScriptRoot '../Modules/RoleAssignments.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '../Modules/ActivityLogAnalyzer.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '../Modules/RoleRecommendations.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '../Modules/OpenAIEnhancements.psm1') -Force

Write-Host "Azure IAM Analyzer triggered"

# Parse input parameters
$subscriptionIds = $Request.Query.SubscriptionIds ?? $Request.Body.SubscriptionIds
$analysisWindowDays = $Request.Query.AnalysisWindowDays ?? $Request.Body.AnalysisWindowDays ?? 90
$logAnalyticsWorkspaceId = $Request.Query.LogAnalyticsWorkspaceId ?? $Request.Body.LogAnalyticsWorkspaceId
$enableAIEnhancements = $Request.Query.EnableAIEnhancements ?? $Request.Body.EnableAIEnhancements ?? $false
$includePatternAnalysis = $Request.Query.IncludePatternAnalysis ?? $Request.Body.IncludePatternAnalysis ?? $false
$includeExecutiveSummary = $Request.Query.IncludeExecutiveSummary ?? $Request.Body.IncludeExecutiveSummary ?? $false

# Validate inputs
if (-not $subscriptionIds) {
    Push-OutputBinding -Name Response -Value ([HttpResponseContext]@{
        StatusCode = [HttpStatusCode]::BadRequest
        Body = @{
            error = "SubscriptionIds parameter is required (single ID or array of IDs)"
        } | ConvertTo-Json
    })
    return
}

# Ensure subscriptionIds is an array
if ($subscriptionIds -is [string]) {
    $subscriptionIds = @($subscriptionIds)
}

Write-Host "Analyzing $($subscriptionIds.Count) subscription(s) with $analysisWindowDays day window"

try {
    # Connect to Azure using Managed Identity
    Connect-AzAccount -Identity -ErrorAction Stop | Out-Null
    
    $results = @()
    
    foreach ($subId in $subscriptionIds) {
        Write-Host "Processing subscription: $subId"
        
        # Set context
        Set-AzContext -SubscriptionId $subId -ErrorAction Stop | Out-Null
        
        # Step 1: Get privileged role assignments
        Write-Host "  Retrieving privileged role assignments..."
        $privilegedAssignments = Get-PrivilegedRoleAssignments -SubscriptionId $subId
        
        if ($privilegedAssignments.Count -eq 0) {
            Write-Host "  No privileged role assignments found"
            continue
        }
        
        Write-Host "  Found $($privilegedAssignments.Count) privileged assignment(s)"
        
        # Step 2: Get activity log data
        Write-Host "  Querying activity logs (${analysisWindowDays} days)..."
        $activityData = Get-ActivityLogData `
            -SubscriptionId $subId `
            -DaysBack $analysisWindowDays `
            -LogAnalyticsWorkspaceId $logAnalyticsWorkspaceId
        
        Write-Host "  Retrieved $($activityData.Count) activity log entries"
        
        # Step 3: Analyze and generate recommendations
        Write-Host "  Generating role recommendations..."
        $recommendations = Get-RoleRecommendations `
            -PrivilegedAssignments $privilegedAssignments `
            -ActivityData $activityData `
            -SubscriptionId $subId
        
        Write-Host "  Generated $($recommendations.Count) recommendation(s)"
        
        $results += @{
            subscriptionId = $subId
            analysisDate = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
            analysisWindowDays = $analysisWindowDays
            privilegedIdentitiesCount = $privilegedAssignments.Count
            recommendations = $recommendations
        }
    }
    
    # Return results
    $output = @{
        status = "success"
        analyzedSubscriptions = $subscriptionIds.Count
        results = $results
    }
    
    # Add AI enhancements if requested
    if ($enableAIEnhancements) {
        Write-Host "Applying AI enhancements..."
        $output = Add-AIEnhancements `
            -AnalysisResults $output `
            -IncludePatternAnalysis:$includePatternAnalysis `
            -IncludeExecutiveSummary:$includeExecutiveSummary
    }
    
    Push-OutputBinding -Name Response -Value ([HttpResponseContext]@{
        StatusCode = [HttpStatusCode]::OK
        Body = ($output | ConvertTo-Json -Depth 10)
        Headers = @{
            "Content-Type" = "application/json"
        }
    })
    
} catch {
    Write-Error "Error during analysis: $_"
    Push-OutputBinding -Name Response -Value ([HttpResponseContext]@{
        StatusCode = [HttpStatusCode]::InternalServerError
        Body = @{
            error = "Analysis failed: $($_.Exception.Message)"
            details = $_.Exception.ToString()
        } | ConvertTo-Json
    })
}
