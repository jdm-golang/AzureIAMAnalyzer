# Azure IAM Analyzer

PowerShell-based Azure Function that analyzes overly broad IAM role assignments and recommends least-privilege alternatives based on actual activity log data.

## Overview

The Azure IAM Analyzer helps organizations improve their security posture by:

- ✅ Identifying identities with privileged roles (Owner, Contributor, User Access Administrator)
- ✅ Analyzing 30/60/90-day activity logs to determine actual permissions used
- ✅ Dynamically matching operations to Azure role definitions
- ✅ Recommending granular built-in roles or custom role definitions
- ✅ Supporting both Log Analytics (KQL) and Activity Log API data sources

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Azure Function (HTTP Trigger)            │
├─────────────────────────────────────────────────────────────┤
│  Input: SubscriptionIds, AnalysisWindowDays, WorkspaceId   │
└────────────────────┬────────────────────────────────────────┘
                     │
        ┌────────────┴────────────┐
        ▼                         ▼
┌───────────────┐        ┌──────────────────┐
│ Get Privileged│        │ Get Activity Log │
│ Assignments   │        │ Data             │
└───────┬───────┘        └────────┬─────────┘
        │                         │
        │  ┌──────────────────────┘
        │  │
        ▼  ▼
┌─────────────────────────┐
│ Role Recommendations    │
│ (Dynamic API Matching)  │
└────────────┬────────────┘
             │
             ▼
┌─────────────────────────┐
│ JSON Output             │
│ - Per-identity analysis │
│ - Recommended roles     │
│ - Confidence levels     │
└─────────────────────────┘
```

## Components

### 1. RoleAssignments Module
- `Get-PrivilegedRoleAssignments`: Retrieves identities with broad permissions
- `Get-RoleDefinitionsCache`: Caches Azure role definitions for dynamic matching

### 2. ActivityLogAnalyzer Module
- `Get-ActivityLogData`: Dual-source data retrieval (Log Analytics → Activity Log API)
- `Get-ActivityFromLogAnalytics`: KQL-based query for Log Analytics workspace
- `Get-ActivityFromAPI`: Fallback to Activity Log REST API

### 3. RoleRecommendations Module
- `Get-RoleRecommendations`: Main recommendation engine
- `Find-BestFitRoles`: Dynamic role matching with scoring
- `Get-ActionCoverage`: Calculates permission coverage and specificity
- `Find-RoleCombination`: Greedy algorithm for multi-role combinations

## Deployment

### Prerequisites

1. **Azure Function App** (PowerShell 7.4 runtime)
2. **Managed Identity** with:
   - `Reader` role on target subscriptions
   - `Log Analytics Reader` on Log Analytics workspaces (if using)
3. **PowerShell Modules** (auto-installed via requirements.psd1):
   - Az.Accounts
   - Az.Resources
   - Az.Monitor
   - Az.OperationalInsights

### Step 1: Create Function App

```bash
# Create Resource Group
az group create --name rg-iam-analyzer --location eastus

# Create Storage Account
az storage account create \
  --name stiamanalyzer \
  --resource-group rg-iam-analyzer \
  --sku Standard_LRS

# Create Function App
az functionapp create \
  --name func-iam-analyzer \
  --resource-group rg-iam-analyzer \
  --storage-account stiamanalyzer \
  --runtime powershell \
  --runtime-version 7.4 \
  --functions-version 4 \
  --os-type Windows
```

### Step 2: Enable Managed Identity

```bash
# Enable system-assigned managed identity
az functionapp identity assign \
  --name func-iam-analyzer \
  --resource-group rg-iam-analyzer

# Get principal ID
PRINCIPAL_ID=$(az functionapp identity show \
  --name func-iam-analyzer \
  --resource-group rg-iam-analyzer \
  --query principalId -o tsv)

echo "Managed Identity Principal ID: $PRINCIPAL_ID"
```

### Step 3: Assign RBAC Permissions

```bash
# Assign Reader role at subscription level (repeat for each subscription)
az role assignment create \
  --assignee $PRINCIPAL_ID \
  --role "Reader" \
  --scope "/subscriptions/<SUBSCRIPTION_ID>"

# Assign Log Analytics Reader (if using Log Analytics)
az role assignment create \
  --assignee $PRINCIPAL_ID \
  --role "Log Analytics Reader" \
  --scope "/subscriptions/<SUBSCRIPTION_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.OperationalInsights/workspaces/<WORKSPACE_NAME>"
```

### Step 4: Deploy Code

```bash
# Package and deploy
cd AzureIAMAnalyzer
func azure functionapp publish func-iam-analyzer
```

## Usage

### Azure Function (HTTP Trigger)

**Endpoint**: `https://func-iam-analyzer.azurewebsites.net/api/AnalyzeIAM?code=<function_key>`

**Request (GET)**:
```
GET /api/AnalyzeIAM?SubscriptionIds=<sub-id>&AnalysisWindowDays=90&LogAnalyticsWorkspaceId=<workspace-id>
```

**Request (POST)**:
```json
{
  "SubscriptionIds": ["sub-id-1", "sub-id-2"],
  "AnalysisWindowDays": 90,
  "LogAnalyticsWorkspaceId": "workspace-guid"
}
```

**Response**:
```json
{
  "status": "success",
  "analyzedSubscriptions": 2,
  "results": [
    {
      "subscriptionId": "12345678-1234-1234-1234-123456789012",
      "analysisDate": "2026-06-11T10:00:00Z",
      "analysisWindowDays": 90,
      "privilegedIdentitiesCount": 5,
      "recommendations": [
        {
          "PrincipalId": "user-guid",
          "PrincipalName": "john.doe@company.com",
          "PrincipalType": "User",
          "CurrentRoles": ["Contributor"],
          "ActivityFound": true,
          "TotalOperations": 234,
          "UniqueActions": 12,
          "ActionsPerformed": [
            "Microsoft.Storage/storageAccounts/write",
            "Microsoft.Storage/storageAccounts/blobServices/containers/read"
          ],
          "RecommendationType": "Replace",
          "RecommendedAction": "Replace privileged roles with more granular alternatives",
          "RecommendedRoles": [
            {
              "RoleName": "Storage Blob Data Contributor",
              "IsCustom": false,
              "Description": "Allows read, write and delete access to Azure Storage blob containers and data",
              "Coverage": 100,
              "ExcessPermissions": 3,
              "Strategy": "SingleRole"
            }
          ],
          "ConfidenceLevel": "High"
        }
      ]
    }
  ]
}
```

### Local Testing

```powershell
# Single subscription
.\Test-LocalRun.ps1 -SubscriptionIds "12345678-1234-1234-1234-123456789012" -AnalysisWindowDays 30

# Multiple subscriptions with Log Analytics
.\Test-LocalRun.ps1 `
  -SubscriptionIds @("sub1-guid", "sub2-guid") `
  -AnalysisWindowDays 90 `
  -LogAnalyticsWorkspaceId "workspace-guid"
```

## Output Fields

### Recommendation Object

| Field | Type | Description |
|-------|------|-------------|
| `PrincipalId` | string | Azure AD object ID of the identity |
| `PrincipalName` | string | Display name or UPN |
| `PrincipalType` | string | User, ServicePrincipal, Group |
| `CurrentRoles` | array | Currently assigned privileged roles |
| `ActivityFound` | boolean | Whether activity was detected in analysis window |
| `TotalOperations` | int | Total number of operations performed |
| `UniqueActions` | int | Number of unique actions |
| `ActionsPerformed` | array | List of unique action strings |
| `RecommendationType` | string | NoActivity, Replace, CustomRole |
| `RecommendedAction` | string | Human-readable recommendation |
| `RecommendedRoles` | array | Suggested roles with scoring |
| `ConfidenceLevel` | string | High, Medium, Low |

### Recommended Role Object

| Field | Type | Description |
|-------|------|-------------|
| `RoleName` | string | Azure role name |
| `IsCustom` | boolean | Built-in or custom role |
| `Description` | string | Role description |
| `Coverage` | int | Percentage of required actions covered |
| `ExcessPermissions` | int | Number of permissions beyond required |
| `Strategy` | string | SingleRole, Combination, PartialMatch |

## Recommendation Types

1. **NoActivity**: No operations detected in analysis window
   - **Action**: Consider removing role assignment or investigating unused access

2. **Replace**: Matching built-in roles found
   - **Action**: Replace privileged role with recommended granular role(s)

3. **CustomRole**: No built-in role provides exact fit
   - **Action**: Create custom role with specific actions list

## Configuration

### Analysis Window

- Default: 90 days
- Supported: 30, 60, 90, 180 days
- Note: Activity Log API limited to 90 days; use Log Analytics for longer periods

### Data Source Priority

1. **Log Analytics Workspace** (preferred)
   - Better performance for large datasets
   - KQL query optimization
   - Supports extended retention

2. **Activity Log API** (fallback)
   - No additional configuration needed
   - 90-day retention limit
   - API throttling considerations

## Limitations

- **Activity Log Retention**: Maximum 90 days via Activity Log API
- **Role Combination**: Limited to 3 roles per recommendation
- **Custom Actions**: New Azure operations may not have role mappings initially
- **Data Latency**: Activity logs may have 5-15 minute delay

## Security Considerations

1. **Least Privilege**: Function's managed identity only needs Reader access
2. **No Modifications**: Analyzer is read-only; does not modify role assignments
3. **Sensitive Data**: Output may contain identity information; secure appropriately
4. **Audit Logs**: All function invocations logged to Application Insights

## Troubleshooting

### "No activity data retrieved"
- Verify Log Analytics workspace ID is correct
- Check managed identity has Log Analytics Reader permission
- Confirm Activity Log diagnostic settings are enabled

### "Failed to retrieve role assignments"
- Verify managed identity has Reader role on subscription
- Check subscription ID is valid
- Ensure Az.Resources module loaded

### "Timeout on large subscriptions"
- Increase function timeout in host.json
- Consider narrowing analysis window
- Use Log Analytics instead of Activity Log API

## Roadmap

- [ ] Support for Management Group scopes
- [ ] Historical trend analysis (compare multiple time windows)
- [ ] Automated remediation scripts generation
- [ ] Integration with Azure Policy
- [ ] Email/Teams notifications
- [ ] Power BI dashboard template

## Contributing

Contributions welcome! Areas for improvement:

1. Enhanced role combination algorithms
2. Machine learning for access pattern detection
3. Support for custom role templates
4. Integration with Azure Sentinel

## License

MIT License - see LICENSE file

## Support

For issues and questions:
- GitHub Issues: [repository URL]
- Documentation: [wiki URL]
