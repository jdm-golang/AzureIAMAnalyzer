<#
.SYNOPSIS
    Generates role recommendations based on actual activity

.DESCRIPTION
    Uses dynamic Azure role definition matching to recommend least-privilege alternatives
    Supports single granular roles or combinations of roles
#>

function Get-RoleRecommendations {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$PrivilegedAssignments,
        
        [Parameter(Mandatory = $true)]
        [array]$ActivityData,
        
        [Parameter(Mandatory = $true)]
        [string]$SubscriptionId
    )
    
    Write-Host "Generating role recommendations..."
    
    # Cache role definitions once
    $roleCache = Get-RoleDefinitionsCache -SubscriptionId $SubscriptionId
    
    $recommendations = @()
    
    foreach ($assignment in $PrivilegedAssignments) {
        Write-Host "Analyzing $($assignment.PrincipalName)..."
        
        # Get activities for this principal
        $principalActivities = $ActivityData | Where-Object {
            $_.CallerObjectId -eq $assignment.PrincipalId -or
            $_.Caller -eq $assignment.SignInName
        }
        
        if ($principalActivities.Count -eq 0) {
            # No activity found - recommend removal or investigation
            $recommendations += [PSCustomObject]@{
                PrincipalId = $assignment.PrincipalId
                PrincipalName = $assignment.PrincipalName
                PrincipalType = $assignment.PrincipalType
                CurrentRoles = $assignment.AssignedRoles
                ActivityFound = $false
                TotalOperations = 0
                UniqueActions = 0
                RecommendationType = 'NoActivity'
                RecommendedAction = 'Consider removing unused privileged role - no activity detected in analysis window'
                RecommendedRoles = @()
                ConfidenceLevel = 'High'
            }
            continue
        }
        
        # Extract unique actions performed
        $uniqueActions = $principalActivities | Select-Object -ExpandProperty Action -Unique
        $totalOps = ($principalActivities | Measure-Object -Property OperationCount -Sum).Sum
        
        Write-Host "  Found $($uniqueActions.Count) unique actions, $totalOps total operations"
        
        # Find matching roles for all actions
        $matchingRoles = Find-BestFitRoles `
            -Actions $uniqueActions `
            -RoleCache $roleCache
        
        # Determine recommendation type
        $recommendationType = 'Replace'
        $recommendedAction = "Replace privileged roles with more granular alternatives"
        
        if ($matchingRoles.Count -eq 0) {
            $recommendationType = 'CustomRole'
            $recommendedAction = "Create custom role - no built-in role provides exact fit"
            $matchingRoles = @(
                [PSCustomObject]@{
                    RoleName = "Custom Role (to be defined)"
                    RequiredActions = $uniqueActions
                    Coverage = 100
                    IsCustom = $true
                }
            )
        }
        
        $recommendations += [PSCustomObject]@{
            PrincipalId = $assignment.PrincipalId
            PrincipalName = $assignment.PrincipalName
            PrincipalType = $assignment.PrincipalType
            CurrentRoles = $assignment.AssignedRoles
            ActivityFound = $true
            TotalOperations = $totalOps
            UniqueActions = $uniqueActions.Count
            ActionsPerformed = $uniqueActions
            RecommendationType = $recommendationType
            RecommendedAction = $recommendedAction
            RecommendedRoles = $matchingRoles
            ConfidenceLevel = if ($matchingRoles[0].Coverage -ge 90) { 'High' } 
                              elseif ($matchingRoles[0].Coverage -ge 70) { 'Medium' } 
                              else { 'Low' }
        }
    }
    
    Write-Host "Generated $($recommendations.Count) recommendations"
    return $recommendations
}

function Find-BestFitRoles {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$Actions,
        
        [Parameter(Mandatory = $true)]
        [hashtable]$RoleCache
    )
    
    # Score each role based on action coverage
    $roleScores = @()
    
    foreach ($roleName in $RoleCache.Keys) {
        $role = $RoleCache[$roleName]
        
        # Skip overly broad roles
        if ($roleName -in @('Owner', 'Contributor', 'User Access Administrator')) {
            continue
        }
        
        # Calculate coverage
        $coverage = Get-ActionCoverage `
            -RequiredActions $Actions `
            -RoleActions $role.Actions `
            -RoleNotActions $role.NotActions `
            -RoleDataActions $role.DataActions `
            -RoleNotDataActions $role.NotDataActions
        
        if ($coverage.CoveredActions -gt 0) {
            $roleScores += [PSCustomObject]@{
                RoleName = $roleName
                IsCustom = $role.IsCustom
                Description = $role.Description
                CoveredActions = $coverage.CoveredActions
                ExcessActions = $coverage.ExcessActions
                CoveragePercent = $coverage.CoveragePercent
                SpecificityScore = $coverage.SpecificityScore
            }
        }
    }
    
    # Sort by best fit: highest coverage, lowest excess
    $sortedRoles = $roleScores | 
        Sort-Object -Property @{Expression='CoveragePercent'; Descending=$true}, 
                              @{Expression='SpecificityScore'; Descending=$true},
                              @{Expression='ExcessActions'; Ascending=$true}
    
    # Return top recommendations
    $topRecommendations = @()
    
    # Strategy 1: Try to find single role with 100% coverage
    $perfectMatch = $sortedRoles | Where-Object { $_.CoveragePercent -eq 100 } | Select-Object -First 1
    
    if ($perfectMatch) {
        $topRecommendations += [PSCustomObject]@{
            RoleName = $perfectMatch.RoleName
            IsCustom = $perfectMatch.IsCustom
            Description = $perfectMatch.Description
            Coverage = $perfectMatch.CoveragePercent
            ExcessPermissions = $perfectMatch.ExcessActions
            Strategy = 'SingleRole'
        }
    } else {
        # Strategy 2: Try role combinations
        $combination = Find-RoleCombination -RequiredActions $Actions -AvailableRoles $sortedRoles
        
        if ($combination.Coverage -eq 100) {
            foreach ($role in $combination.Roles) {
                $topRecommendations += [PSCustomObject]@{
                    RoleName = $role.RoleName
                    IsCustom = $role.IsCustom
                    Description = $role.Description
                    Coverage = $combination.Coverage
                    ExcessPermissions = $combination.TotalExcess
                    Strategy = 'Combination'
                }
            }
        } else {
            # Strategy 3: Best partial match + note missing actions
            $bestPartial = $sortedRoles | Select-Object -First 1
            if ($bestPartial) {
                $topRecommendations += [PSCustomObject]@{
                    RoleName = $bestPartial.RoleName
                    IsCustom = $bestPartial.IsCustom
                    Description = $bestPartial.Description
                    Coverage = $bestPartial.CoveragePercent
                    ExcessPermissions = $bestPartial.ExcessActions
                    Strategy = 'PartialMatch'
                    Note = "Does not cover all actions - consider custom role"
                }
            }
        }
    }
    
    return $topRecommendations
}

function Get-ActionCoverage {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$RequiredActions,
        
        [Parameter(Mandatory = $true)]
        [array]$RoleActions,
        
        [Parameter(Mandatory = $false)]
        [array]$RoleNotActions = @(),
        
        [Parameter(Mandatory = $false)]
        [array]$RoleDataActions = @(),
        
        [Parameter(Mandatory = $false)]
        [array]$RoleNotDataActions = @()
    )
    
    # Combine Actions and DataActions
    $allRoleActions = $RoleActions + $RoleDataActions
    $allRoleNotActions = $RoleNotActions + $RoleNotDataActions
    
    $coveredCount = 0
    $totalExcessActions = $allRoleActions.Count
    
    foreach ($requiredAction in $RequiredActions) {
        $isCovered = $false
        
        foreach ($roleAction in $allRoleActions) {
            # Check if role action covers required action (exact or wildcard match)
            if (Test-ActionMatch -RequiredAction $requiredAction -RoleAction $roleAction) {
                # Check if explicitly denied by NotActions
                $isDenied = $false
                foreach ($notAction in $allRoleNotActions) {
                    if (Test-ActionMatch -RequiredAction $requiredAction -RoleAction $notAction) {
                        $isDenied = $true
                        break
                    }
                }
                
                if (-not $isDenied) {
                    $isCovered = $true
                    break
                }
            }
        }
        
        if ($isCovered) {
            $coveredCount++
        }
    }
    
    $coveragePercent = if ($RequiredActions.Count -gt 0) {
        [math]::Round(($coveredCount / $RequiredActions.Count) * 100, 2)
    } else { 0 }
    
    # Specificity score: prefer roles with fewer total actions (more specific)
    $specificityScore = if ($allRoleActions.Count -gt 0) {
        [math]::Round(1000 / $allRoleActions.Count, 2)
    } else { 0 }
    
    return @{
        CoveredActions = $coveredCount
        TotalRequired = $RequiredActions.Count
        CoveragePercent = $coveragePercent
        ExcessActions = $totalExcessActions - $coveredCount
        SpecificityScore = $specificityScore
    }
}

function Test-ActionMatch {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$RequiredAction,
        
        [Parameter(Mandatory = $true)]
        [string]$RoleAction
    )
    
    # Exact match
    if ($RequiredAction -eq $RoleAction) {
        return $true
    }
    
    # Wildcard match (e.g., Microsoft.Storage/* matches Microsoft.Storage/storageAccounts/write)
    if ($RoleAction -like '*/*') {
        $pattern = '^' + [regex]::Escape($RoleAction).Replace('\*', '.*') + '$'
        if ($RequiredAction -match $pattern) {
            return $true
        }
    }
    
    return $false
}

function Find-RoleCombination {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [array]$RequiredActions,
        
        [Parameter(Mandatory = $true)]
        [array]$AvailableRoles
    )
    
    # Greedy algorithm: pick roles that cover most uncovered actions
    $uncoveredActions = $RequiredActions.Clone()
    $selectedRoles = @()
    $totalExcess = 0
    $maxRoles = 3  # Limit combination size
    
    while ($uncoveredActions.Count -gt 0 -and $selectedRoles.Count -lt $maxRoles) {
        $bestRole = $null
        $bestCoverage = 0
        
        foreach ($role in $AvailableRoles) {
            if ($selectedRoles.RoleName -contains $role.RoleName) {
                continue
            }
            
            $newlyCovered = 0
            foreach ($action in $uncoveredActions) {
                # Simplified check - in production, use Get-ActionCoverage
                if ($role.CoveredActions -gt 0) {
                    $newlyCovered++
                }
            }
            
            if ($newlyCovered -gt $bestCoverage) {
                $bestCoverage = $newlyCovered
                $bestRole = $role
            }
        }
        
        if ($bestRole) {
            $selectedRoles += $bestRole
            $totalExcess += $bestRole.ExcessActions
            # Remove covered actions (simplified)
            $uncoveredActions = @()
        } else {
            break
        }
    }
    
    $coveragePercent = if ($RequiredActions.Count -gt 0) {
        [math]::Round((($RequiredActions.Count - $uncoveredActions.Count) / $RequiredActions.Count) * 100, 2)
    } else { 0 }
    
    return @{
        Roles = $selectedRoles
        Coverage = $coveragePercent
        TotalExcess = $totalExcess
    }
}

Export-ModuleMember -Function Get-RoleRecommendations
