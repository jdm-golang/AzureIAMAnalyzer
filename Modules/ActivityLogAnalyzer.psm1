<#
.SYNOPSIS
    Retrieves and analyzes Azure activity log data

.DESCRIPTION
    Dual-mode support: Log Analytics workspace (KQL) preferred, Activity Log API fallback
    Aggregates operations by identity and extracts unique actions
#>

function Get-ActivityLogData {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$SubscriptionId,
        
        [Parameter(Mandatory = $false)]
        [int]$DaysBack = 90,
        
        [Parameter(Mandatory = $false)]
        [string]$LogAnalyticsWorkspaceId = $null
    )
    
    Write-Host "Retrieving activity log data for last $DaysBack days..."
    
    $startTime = (Get-Date).AddDays(-$DaysBack)
    $endTime = Get-Date
    
    # Try Log Analytics first if workspace ID provided
    if ($LogAnalyticsWorkspaceId) {
        Write-Host "Attempting Log Analytics query..."
        try {
            $data = Get-ActivityFromLogAnalytics `
                -WorkspaceId $LogAnalyticsWorkspaceId `
                -SubscriptionId $SubscriptionId `
                -StartTime $startTime `
                -EndTime $endTime
            
            if ($data.Count -gt 0) {
                Write-Host "Successfully retrieved $($data.Count) records from Log Analytics"
                return $data
            }
        } catch {
            Write-Warning "Log Analytics query failed: $_. Falling back to Activity Log API..."
        }
    }
    
    # Fallback to Activity Log API
    Write-Host "Using Activity Log API..."
    return Get-ActivityFromAPI `
        -SubscriptionId $SubscriptionId `
        -StartTime $startTime `
        -EndTime $endTime
}

function Get-ActivityFromLogAnalytics {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$WorkspaceId,
        
        [Parameter(Mandatory = $true)]
        [string]$SubscriptionId,
        
        [Parameter(Mandatory = $true)]
        [datetime]$StartTime,
        
        [Parameter(Mandatory = $true)]
        [datetime]$EndTime
    )
    
    # KQL query to get activity log data
    $kqlQuery = @"
AzureActivity
| where TimeGenerated between (datetime('$($StartTime.ToString("yyyy-MM-ddTHH:mm:ssZ"))') .. datetime('$($EndTime.ToString("yyyy-MM-ddTHH:mm:ssZ"))'))
| where SubscriptionId == '$SubscriptionId'
| where ActivityStatusValue == 'Success'
| where isnotempty(Caller)
| project 
    TimeGenerated,
    Caller,
    CallerObjectId = tostring(parse_json(Claims).['http://schemas.microsoft.com/identity/claims/objectidentifier']),
    OperationNameValue,
    ResourceProviderValue,
    ResourceGroup,
    ResourceId,
    Authorization = parse_json(Authorization)
| extend 
    Action = tostring(Authorization.action),
    Scope = tostring(Authorization.scope)
| where isnotempty(Action)
| summarize 
    OperationCount = count(),
    FirstSeen = min(TimeGenerated),
    LastSeen = max(TimeGenerated),
    AffectedResources = dcount(ResourceId)
    by Caller, CallerObjectId, Action
| order by Caller asc, OperationCount desc
"@
    
    try {
        $queryResults = Invoke-AzOperationalInsightsQuery `
            -WorkspaceId $WorkspaceId `
            -Query $kqlQuery `
            -ErrorAction Stop
        
        $activities = @()
        
        foreach ($row in $queryResults.Results) {
            $activities += [PSCustomObject]@{
                Caller = $row.Caller
                CallerObjectId = $row.CallerObjectId
                Action = $row.Action
                OperationCount = [int]$row.OperationCount
                FirstSeen = $row.FirstSeen
                LastSeen = $row.LastSeen
                AffectedResources = [int]$row.AffectedResources
                Source = 'LogAnalytics'
            }
        }
        
        return $activities
        
    } catch {
        Write-Error "Log Analytics query failed: $_"
        throw
    }
}

function Get-ActivityFromAPI {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$SubscriptionId,
        
        [Parameter(Mandatory = $true)]
        [datetime]$StartTime,
        
        [Parameter(Mandatory = $true)]
        [datetime]$EndTime
    )
    
    Write-Host "Querying Activity Log API..."
    
    try {
        # Activity Log API has 90-day retention and pagination limits
        $allEvents = @()
        $filter = "eventTimestamp ge '$($StartTime.ToString("yyyy-MM-ddTHH:mm:ssZ"))' and eventTimestamp le '$($EndTime.ToString("yyyy-MM-ddTHH:mm:ssZ"))' and status eq 'Succeeded'"
        
        # Get activity log events
        $events = Get-AzActivityLog `
            -StartTime $StartTime `
            -EndTime $EndTime `
            -Status 'Succeeded' `
            -MaxRecord 10000 `
            -WarningAction SilentlyContinue
        
        # Process and aggregate by caller and operation
        $aggregated = $events | 
            Where-Object { $_.Caller -and $_.OperationName.Value } |
            Group-Object -Property @{Expression={$_.Caller}}, @{Expression={$_.OperationName.Value}} |
            ForEach-Object {
                $callerObjectId = $_.Group[0].Claims.Content.'http://schemas.microsoft.com/identity/claims/objectidentifier'
                
                [PSCustomObject]@{
                    Caller = $_.Group[0].Caller
                    CallerObjectId = $callerObjectId
                    Action = $_.Group[0].OperationName.Value
                    OperationCount = $_.Count
                    FirstSeen = ($_.Group | Measure-Object -Property EventTimestamp -Minimum).Minimum
                    LastSeen = ($_.Group | Measure-Object -Property EventTimestamp -Maximum).Maximum
                    AffectedResources = ($_.Group | Select-Object -ExpandProperty ResourceId -Unique).Count
                    Source = 'ActivityLogAPI'
                }
            }
        
        Write-Host "Aggregated $($aggregated.Count) unique caller-operation pairs"
        return $aggregated
        
    } catch {
        Write-Error "Activity Log API query failed: $_"
        throw
    }
}

Export-ModuleMember -Function Get-ActivityLogData
