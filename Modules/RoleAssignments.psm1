<#
.SYNOPSIS
    Retrieves privileged role assignments from Azure subscriptions

.DESCRIPTION
    Identifies identities with overly broad permissions (Contributor, Owner, User Access Administrator)
    and caches Azure role definitions for downstream analysis
#>

function Get-PrivilegedRoleAssignments {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$SubscriptionId
    )
    
    # Define privileged roles to analyze
    $privilegedRoles = @(
        'Owner',
        'Contributor',
        'User Access Administrator',
        'CoAdministrator'
    )
    
    Write-Host "Querying role assignments for subscription $SubscriptionId..."
    
    try {
        # Get all role assignments at subscription scope
        $allAssignments = Get-AzRoleAssignment -Scope "/subscriptions/$SubscriptionId" -ErrorAction Stop
        
        # Filter for privileged roles
        $privilegedAssignments = $allAssignments | Where-Object {
            $privilegedRoles -contains $_.RoleDefinitionName
        }
        
        # Group by principal (identity)
        $groupedByPrincipal = $privilegedAssignments | Group-Object -Property ObjectId
        
        $results = @()
        
        foreach ($group in $groupedByPrincipal) {
            $principal = $group.Group[0]
            $assignedRoles = $group.Group | Select-Object -ExpandProperty RoleDefinitionName -Unique
            
            $results += [PSCustomObject]@{
                PrincipalId = $principal.ObjectId
                PrincipalName = $principal.DisplayName
                PrincipalType = $principal.ObjectType
                SignInName = $principal.SignInName
                AssignedRoles = $assignedRoles
                AssignmentCount = $group.Count
                Scopes = $group.Group | Select-Object -ExpandProperty Scope -Unique
            }
        }
        
        Write-Host "Found $($results.Count) principals with privileged roles"
        return $results
        
    } catch {
        Write-Error "Failed to retrieve role assignments: $_"
        throw
    }
}

function Get-RoleDefinitionsCache {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$SubscriptionId
    )
    
    Write-Host "Caching Azure role definitions for subscription $SubscriptionId..."
    
    try {
        # Get all role definitions (built-in and custom)
        $roleDefinitions = Get-AzRoleDefinition -Scope "/subscriptions/$SubscriptionId" -ErrorAction Stop
        
        # Create indexed cache for fast lookups
        $cache = @{}
        
        foreach ($role in $roleDefinitions) {
            $cache[$role.Name] = @{
                Id = $role.Id
                Name = $role.Name
                Description = $role.Description
                IsCustom = $role.IsCustom
                Actions = $role.Actions
                NotActions = $role.NotActions
                DataActions = $role.DataActions
                NotDataActions = $role.NotDataActions
                AssignableScopes = $role.AssignableScopes
            }
        }
        
        Write-Host "Cached $($cache.Count) role definitions"
        return $cache
        
    } catch {
        Write-Error "Failed to retrieve role definitions: $_"
        throw
    }
}

Export-ModuleMember -Function Get-PrivilegedRoleAssignments, Get-RoleDefinitionsCache
