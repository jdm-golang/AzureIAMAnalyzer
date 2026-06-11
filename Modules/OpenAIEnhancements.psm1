<#
.SYNOPSIS
    Azure OpenAI integration for enhanced IAM analysis

.DESCRIPTION
    Provides LLM-enhanced recommendations and pattern analysis using Azure OpenAI Service
    Requires Azure OpenAI endpoint, API key, and deployment name configuration
#>

function Initialize-AzureOpenAI {
    [CmdletBinding()]
    param()
    
    # Check for required Azure OpenAI environment variables
    $endpoint = $env:AZURE_OPENAI_ENDPOINT
    $apiKey = $env:AZURE_OPENAI_API_KEY  
    $deployment = $env:AZURE_OPENAI_DEPLOYMENT_NAME
    
    if (-not $endpoint) {
        Write-Warning "AZURE_OPENAI_ENDPOINT not set. AI features disabled. Example: https://your-resource.openai.azure.com/"
        return $false
    }
    
    if (-not $apiKey) {
        Write-Warning "AZURE_OPENAI_API_KEY not set. AI features disabled."
        return $false
    }
    
    if (-not $deployment) {
        Write-Warning "AZURE_OPENAI_DEPLOYMENT_NAME not set. Using default 'gpt-4'."
        $script:AzureOpenAIDeployment = "gpt-4"
    } else {
        $script:AzureOpenAIDeployment = $deployment
    }
    
    # Store configuration
    $script:AzureOpenAIEndpoint = $endpoint.TrimEnd('/')
    $script:AzureOpenAIApiKey = $apiKey
    $script:AzureOpenAIApiVersion = "2024-02-15-preview"
    
    return $true
}

function Invoke-AzureOpenAICompletion {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Prompt,
        
        [Parameter(Mandatory = $false)]
        [int]$MaxTokens = 2000,
        
        [Parameter(Mandatory = $false)]
        [double]$Temperature = 0.7
    )
    
    # Build Azure OpenAI REST API URL
    $url = "$($script:AzureOpenAIEndpoint)/openai/deployments/$($script:AzureOpenAIDeployment)/chat/completions?api-version=$($script:AzureOpenAIApiVersion)"
    
    # Build request body
    $body = @{
        messages = @(
            @{
                role = "system"
                content = "You are an Azure security and IAM expert providing detailed analysis and recommendations."
            },
            @{
                role = "user"
                content = $Prompt
            }
        )
        max_tokens = $MaxTokens
        temperature = $Temperature
    } | ConvertTo-Json -Depth 10
    
    # Make REST API call
    try {
        $response = Invoke-RestMethod -Uri $url -Method POST -Headers @{
            "api-key" = $script:AzureOpenAIApiKey
            "Content-Type" = "application/json"
        } -Body $body -ErrorAction Stop
        
        return $response.choices[0].message.content
    } catch {
        Write-Warning "Azure OpenAI API call failed: $($_.Exception.Message)"
        return $null
    }
}

function Get-EnhancedRecommendationExplanation {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [object]$Recommendation
    )
    
    if (-not (Initialize-AzureOpenAI)) {
        return $null
    }
    
    Write-Host "Generating AI-enhanced explanation for $($Recommendation.PrincipalName)..." -ForegroundColor Cyan
    
    # Build context for LLM
    $prompt = @"
You are an Azure security expert analyzing IAM role assignments. Provide a clear, actionable explanation for the following recommendation.

CURRENT STATE:
- Identity: $($Recommendation.PrincipalName) ($($Recommendation.PrincipalType))
- Current Roles: $($Recommendation.CurrentRoles -join ', ')
- Activity Found: $($Recommendation.ActivityFound)
- Unique Actions Performed: $($Recommendation.UniqueActions)
- Total Operations: $($Recommendation.TotalOperations)

RECOMMENDATION:
- Type: $($Recommendation.RecommendationType)
- Action: $($Recommendation.RecommendedAction)
- Confidence: $($Recommendation.ConfidenceLevel)
$(if ($Recommendation.RecommendedRoles) {
"- Recommended Roles: $(($Recommendation.RecommendedRoles | ForEach-Object { $_.RoleName }) -join ', ')"
})

$(if ($Recommendation.ActionsPerformed) {
"ACTIONS PERFORMED (sample):
$($Recommendation.ActionsPerformed | Select-Object -First 10 | ForEach-Object { "- $_" } | Out-String)"
})

Provide:
1. WHY this recommendation makes sense (2-3 sentences)
2. RISK ASSESSMENT if current state continues (1-2 sentences)
3. IMPLEMENTATION STEPS (3-5 bullet points)
4. VALIDATION CHECKLIST (2-3 items to verify after change)

Be concise, technical, and actionable. Focus on security and least-privilege principles.
"@

    try {
        $response = Invoke-AzureOpenAICompletion -Prompt $prompt -MaxTokens 800 -Temperature 0.7
        
        if ($response) {
            return @{
                Explanation = $response
                Model = $script:AzureOpenAIDeployment
                GeneratedAt = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
            }
        }
        
        return $null
        
    } catch {
        Write-Warning "Failed to generate AI explanation: $_"
        return $null
    }
}

function Get-PatternAnalysis {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$ActivityData,
        
        [Parameter(Mandatory = $true)]
        [object]$PrincipalInfo,
        
        [Parameter(Mandatory = $false)]
        [int]$AnalysisWindowDays = 90
    )
    
    if (-not (Initialize-AzureOpenAI)) {
        return $null
    }
    
    Write-Host "Analyzing access patterns for $($PrincipalInfo.PrincipalName)..." -ForegroundColor Cyan
    
    # Aggregate temporal patterns
    $patterns = $ActivityData | Group-Object -Property { 
        $_.FirstSeen.DayOfWeek 
    } | Select-Object Name, Count | Sort-Object Count -Descending
    
    $hourlyPatterns = $ActivityData | Group-Object -Property {
        $_.FirstSeen.Hour
    } | Select-Object Name, Count | Sort-Object Count -Descending
    
    # Recent vs historical activity
    $midpoint = (Get-Date).AddDays(-($AnalysisWindowDays / 2))
    $recentActivity = $ActivityData | Where-Object { $_.LastSeen -gt $midpoint }
    $historicalActivity = $ActivityData | Where-Object { $_.FirstSeen -lt $midpoint }
    
    $prompt = @"
You are an Azure security analyst examining access patterns for anomalies and trends.

IDENTITY: $($PrincipalInfo.PrincipalName) ($($PrincipalInfo.PrincipalType))
ANALYSIS WINDOW: $AnalysisWindowDays days
CURRENT ROLES: $($PrincipalInfo.AssignedRoles -join ', ')

ACTIVITY SUMMARY:
- Total unique actions: $($ActivityData.Count)
- Total operations: $(($ActivityData | Measure-Object -Property OperationCount -Sum).Sum)
- Most active days: $(($patterns | Select-Object -First 3 | ForEach-Object { "$($_.Name) ($($_.Count))" }) -join ', ')
- Most active hours: $(($hourlyPatterns | Select-Object -First 3 | ForEach-Object { "$($_.Name):00 ($($_.Count))" }) -join ', ')
- Recent activity (last $($AnalysisWindowDays/2) days): $($recentActivity.Count) actions
- Historical activity (first $($AnalysisWindowDays/2) days): $($historicalActivity.Count) actions

TOP OPERATIONS:
$($ActivityData | Sort-Object OperationCount -Descending | Select-Object -First 10 | ForEach-Object {
    "- $($_.Action): $($_.OperationCount) times"
} | Out-String)

Analyze and provide:
1. PATTERN SUMMARY: What does this access pattern indicate? (2-3 sentences)
2. ANOMALIES: Any suspicious or unusual activity? (1-2 sentences, or "None detected")
3. TEMPORAL INSIGHTS: Time-based patterns (e.g., business hours only, weekends, 24/7) (1-2 sentences)
4. RISK LEVEL: Low/Medium/High with brief justification (1 sentence)
5. RECOMMENDATIONS: Specific actions based on patterns (2-3 bullet points)

Be concise and focus on security-relevant insights.
"@

    try {
        $response = Invoke-AzureOpenAICompletion -Prompt $prompt -MaxTokens 1000 -Temperature 0.7
        
        if ($response) {
            return @{
                Analysis = $response
                ActivitySummary = @{
                    TotalActions = $ActivityData.Count
                    TotalOperations = ($ActivityData | Measure-Object -Property OperationCount -Sum).Sum
                    MostActiveDays = ($patterns | Select-Object -First 3)
                    MostActiveHours = ($hourlyPatterns | Select-Object -First 3)
                    RecentVsHistorical = @{
                        RecentCount = $recentActivity.Count
                        HistoricalCount = $historicalActivity.Count
                    }
                }
                Model = $script:AzureOpenAIDeployment
                GeneratedAt = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
            }
        }
        
        return $null
        
    } catch {
        Write-Warning "Failed to generate pattern analysis: $_"
        return $null
    }
}

function Get-ExecutiveSummary {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [object]$AnalysisResults
    )
    
    if (-not (Initialize-AzureOpenAI)) {
        return $null
    }
    
    Write-Host "Generating executive summary..." -ForegroundColor Cyan
    
    # Aggregate statistics
    $totalIdentities = $AnalysisResults.results.privilegedIdentitiesCount | Measure-Object -Sum
    $allRecommendations = $AnalysisResults.results | ForEach-Object { $_.recommendations }
    
    $noActivity = ($allRecommendations | Where-Object { -not $_.ActivityFound }).Count
    $replaceRoles = ($allRecommendations | Where-Object { $_.RecommendationType -eq 'Replace' }).Count
    $customRoles = ($allRecommendations | Where-Object { $_.RecommendationType -eq 'CustomRole' }).Count
    $highConfidence = ($allRecommendations | Where-Object { $_.ConfidenceLevel -eq 'High' }).Count
    
    $prompt = @"
You are a CISO preparing an executive summary of an IAM security assessment.

SCOPE:
- Subscriptions Analyzed: $($AnalysisResults.analyzedSubscriptions)
- Analysis Window: $($AnalysisResults.results[0].analysisWindowDays) days
- Total Privileged Identities: $($totalIdentities.Sum)

FINDINGS:
- No Activity Detected: $noActivity identities (potential removal candidates)
- Replace with Granular Roles: $replaceRoles identities
- Custom Role Needed: $customRoles identities
- High Confidence Recommendations: $highConfidence

TOP RISK AREAS:
$(($allRecommendations | Where-Object { -not $_.ActivityFound } | Select-Object -First 5 | ForEach-Object {
    "- $($_.PrincipalName): $($_.CurrentRoles -join ', ') with NO activity"
}) -join "`n")

Provide an executive summary with:
1. OVERVIEW: High-level state of IAM security (2-3 sentences)
2. KEY FINDINGS: Top 3 most important discoveries (3 bullet points)
3. BUSINESS IMPACT: What happens if we don't act? (2-3 sentences)
4. RECOMMENDED ACTIONS: Prioritized next steps (3-5 bullet points)
5. METRICS: Suggested KPIs to track improvement (2-3 items)

Write for C-level executives - clear, non-technical, focused on risk and business value.
"@

    try {
        $response = Invoke-AzureOpenAICompletion -Prompt $prompt -MaxTokens 1200 -Temperature 0.7
        
        if ($response) {
            return @{
                Summary = $response
                Statistics = @{
                    TotalIdentities = $totalIdentities.Sum
                    NoActivity = $noActivity
                    ReplaceRecommendations = $replaceRoles
                    CustomRoleNeeded = $customRoles
                    HighConfidenceCount = $highConfidence
                }
                Model = $script:AzureOpenAIDeployment
                GeneratedAt = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
            }
        }
        
        return $null
        
    } catch {
        Write-Warning "Failed to generate executive summary: $_"
        return $null
    }
}

function Add-AIEnhancements {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [object]$AnalysisResults,
        
        [Parameter(Mandatory = $false)]
        [switch]$IncludePatternAnalysis,
        
        [Parameter(Mandatory = $false)]
        [switch]$IncludeExecutiveSummary,
        
        [Parameter(Mandatory = $false)]
        [string]$Model = "gpt-4"
    )
    
    if (-not (Initialize-OpenAI)) {
        Write-Warning "OpenAI not configured. Returning results without AI enhancements."
        return $AnalysisResults
    }
    
    Write-Host "Adding AI enhancements to analysis results..." -ForegroundColor Cyan
    
    # Enhance each recommendation
    foreach ($result in $AnalysisResults.results) {
        Write-Host "Processing subscription: $($result.subscriptionId)"
        
        foreach ($recommendation in $result.recommendations) {
            # Add explanation for each recommendation
            $explanation = Get-EnhancedRecommendationExplanation `
                -Recommendation $recommendation `
                -Model $Model
            
            if ($explanation) {
                $recommendation | Add-Member -NotePropertyName "AIEnhancement" -NotePropertyValue $explanation -Force
            }
            
            # Add pattern analysis if requested and activity found
            if ($IncludePatternAnalysis -and $recommendation.ActivityFound) {
                # Get activity data for this principal from context (would need to be passed)
                # For now, skip pattern analysis at this level
                Write-Verbose "Pattern analysis requires activity data context"
            }
        }
    }
    
    # Add executive summary if requested
    if ($IncludeExecutiveSummary) {
        $execSummary = Get-ExecutiveSummary -AnalysisResults $AnalysisResults -Model $Model
        if ($execSummary) {
            $AnalysisResults | Add-Member -NotePropertyName "ExecutiveSummary" -NotePropertyValue $execSummary -Force
        }
    }
    
    Write-Host "AI enhancements complete" -ForegroundColor Green
    return $AnalysisResults
}

Export-ModuleMember -Function Initialize-OpenAI, Get-EnhancedRecommendationExplanation, Get-PatternAnalysis, Get-ExecutiveSummary, Add-AIEnhancements
