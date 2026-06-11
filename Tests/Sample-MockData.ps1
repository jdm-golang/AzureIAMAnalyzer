<#
.SYNOPSIS
    Sample test case for IAM Analyzer

.DESCRIPTION
    Demonstrates expected behavior with mock data
#>

# Mock data for testing role recommendation logic
$mockPrivilegedAssignments = @(
    [PSCustomObject]@{
        PrincipalId = "user-1-guid"
        PrincipalName = "john.doe@company.com"
        PrincipalType = "User"
        SignInName = "john.doe@company.com"
        AssignedRoles = @("Contributor")
        AssignmentCount = 1
        Scopes = @("/subscriptions/test-sub-id")
    },
    [PSCustomObject]@{
        PrincipalId = "user-2-guid"
        PrincipalName = "jane.smith@company.com"
        PrincipalType = "User"
        SignInName = "jane.smith@company.com"
        AssignedRoles = @("Owner")
        AssignmentCount = 1
        Scopes = @("/subscriptions/test-sub-id")
    }
)

$mockActivityData = @(
    # User 1: Storage operations only
    [PSCustomObject]@{
        Caller = "john.doe@company.com"
        CallerObjectId = "user-1-guid"
        Action = "Microsoft.Storage/storageAccounts/blobServices/containers/write"
        OperationCount = 15
        FirstSeen = (Get-Date).AddDays(-30)
        LastSeen = (Get-Date).AddDays(-1)
        AffectedResources = 3
        Source = 'LogAnalytics'
    },
    [PSCustomObject]@{
        Caller = "john.doe@company.com"
        CallerObjectId = "user-1-guid"
        Action = "Microsoft.Storage/storageAccounts/blobServices/containers/read"
        OperationCount = 45
        FirstSeen = (Get-Date).AddDays(-30)
        LastSeen = (Get-Date)
        AffectedResources = 5
        Source = 'LogAnalytics'
    }
    # User 2: No activity in window
)

Write-Host "Mock Test Data Generated" -ForegroundColor Green
Write-Host "  Privileged Users: $($mockPrivilegedAssignments.Count)"
Write-Host "  Activity Records: $($mockActivityData.Count)"
Write-Host ""
Write-Host "Expected Outcomes:" -ForegroundColor Yellow
Write-Host "  User 1 (john.doe): Should recommend 'Storage Blob Data Contributor' to replace 'Contributor'"
Write-Host "  User 2 (jane.smith): Should flag as 'NoActivity' - consider removing 'Owner' role"
Write-Host ""

# To use this in local testing, modify Test-LocalRun.ps1 to accept mock data parameter
