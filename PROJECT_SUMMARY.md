# Azure IAM Analyzer - Project Summary

## ✅ Project Complete

**Built**: Azure Function-based IAM analyzer for identifying over-privileged role assignments

**Created**: 2026-06-11

---

## 📁 Project Structure

```
AzureIAMAnalyzer/
├── AnalyzeIAM/                      # Azure Function entry point
│   ├── function.json                 # HTTP trigger configuration
│   └── run.ps1                       # Main orchestration logic
├── Modules/                          # PowerShell modules
│   ├── RoleAssignments.psm1          # Get privileged assignments & cache role definitions
│   ├── ActivityLogAnalyzer.psm1      # Dual-source activity log retrieval
│   └── RoleRecommendations.psm1      # Dynamic role matching engine
├── Tests/                            # Test utilities
│   └── Sample-MockData.ps1           # Mock data for testing
├── Test-LocalRun.ps1                 # Local testing harness
├── New-CustomRoleDefinition.ps1      # Helper for custom role generation
├── host.json                         # Function app configuration
├── requirements.psd1                 # PowerShell dependencies
├── local.settings.json               # Local development settings
├── README.md                         # Full documentation
├── QUICKSTART.md                     # Quick start guide
└── .gitignore                        # Git ignore rules
```

---

## 🎯 Key Features Implemented

### 1. **Dual-Source Activity Analysis** ✅
- Primary: Log Analytics workspace with optimized KQL queries
- Fallback: Activity Log API (90-day retention)
- Automatic failover between sources

### 2. **Dynamic Role Matching** ✅
- Uses Azure Role Definitions API for current role catalog
- Matches operations to permissions via wildcard pattern matching
- Scores roles by coverage, specificity, and excess permissions

### 3. **Intelligent Recommendations** ✅
Three recommendation strategies:
- **SingleRole**: One perfect-fit built-in role
- **Combination**: Multiple granular roles (up to 3)
- **CustomRole**: Generate custom role definition when no built-in matches

### 4. **Multi-Subscription Support** ✅
- Single or multiple subscriptions in one run
- Configurable analysis window (30/60/90/180 days)
- Parallel processing for efficiency

### 5. **Production-Ready** ✅
- Managed Identity authentication
- Comprehensive error handling
- Structured JSON output
- Application Insights logging

---

## 🔧 Technical Implementation

### Role Mapping Strategy: **Dynamic API-Based**
```
Get-AzRoleDefinition → Cache → For each operation:
  1. Find matching roles (Actions/DataActions)
  2. Check NotActions exclusions
  3. Score by coverage & specificity
  4. Rank and recommend top matches
```

**Benefits**:
- Always up-to-date with Azure's role catalog
- No maintenance of static mappings
- Discovers new granular roles automatically

### Recommendation Algorithm
```
For each privileged identity:
  1. Extract unique operations from activity logs
  2. Calculate coverage for all role definitions
  3. Attempt strategies in order:
     a) Perfect single role match (100% coverage)
     b) Role combination (greedy algorithm)
     c) Best partial match + custom role suggestion
  4. Return top recommendation with confidence level
```

---

## 📊 Sample Output

```json
{
  "status": "success",
  "analyzedSubscriptions": 1,
  "results": [{
    "subscriptionId": "...",
    "analysisDate": "2026-06-11T10:00:00Z",
    "analysisWindowDays": 90,
    "privilegedIdentitiesCount": 3,
    "recommendations": [{
      "PrincipalName": "john.doe@company.com",
      "CurrentRoles": ["Contributor"],
      "ActivityFound": true,
      "UniqueActions": 8,
      "RecommendationType": "Replace",
      "RecommendedRoles": [{
        "RoleName": "Storage Blob Data Contributor",
        "Coverage": 100,
        "Strategy": "SingleRole"
      }],
      "ConfidenceLevel": "High"
    }]
  }]
}
```

---

## 🚀 Deployment Options

### Option 1: Local Testing
```powershell
.\Test-LocalRun.ps1 -SubscriptionIds "YOUR-SUB-ID"
```

### Option 2: Azure Function
```bash
func azure functionapp publish YOUR-FUNCTION-NAME
```

### Option 3: Scheduled Pipeline
- Azure DevOps Pipeline
- GitHub Actions
- Azure Logic Apps trigger

---

## 📋 Prerequisites

### Azure Permissions Required
| Resource | Role | Scope |
|----------|------|-------|
| Subscriptions | Reader | Subscription |
| Log Analytics | Log Analytics Reader | Workspace (optional) |

### PowerShell Modules
- Az.Accounts (3.x)
- Az.Resources (7.x)
- Az.Monitor (5.x)
- Az.OperationalInsights (3.x)

---

## 🔒 Security & Compliance

- ✅ **Read-Only**: Analyzer never modifies role assignments
- ✅ **Least Privilege**: Uses minimal permissions (Reader)
- ✅ **Managed Identity**: No credential storage
- ✅ **Audit Trail**: All executions logged to App Insights
- ✅ **Data Privacy**: No PII stored, output contains identity info

---

## 📝 Usage Workflow

1. **Execute Analysis**
   - Run function or local script
   - Specify subscriptions and analysis window

2. **Review Recommendations**
   - Open JSON output
   - Check confidence levels
   - Validate with identity owners

3. **Generate Custom Roles** (if needed)
   ```powershell
   .\New-CustomRoleDefinition.ps1 -RecommendationFile "output.json" -PrincipalId "guid"
   ```

4. **Implement Changes**
   - Test in non-production first
   - Remove old privileged roles
   - Assign recommended granular roles

5. **Re-validate**
   - Run analyzer again
   - Verify improvements
   - Document changes

---

## 🎓 Key Learnings & Design Decisions

### Why Dynamic Mapping?
- Azure releases ~50 new roles per year
- Static mappings become stale quickly
- API-based approach is self-maintaining

### Why Activity Logs?
- Ground truth of actual usage
- Avoids "just in case" permissions
- Identifies inactive assignments

### Why JSON Output?
- Integrates with automation tools
- Easy to parse and process
- Supports downstream workflows

---

## 🔮 Future Enhancements

Potential improvements (not implemented):

1. **Historical Trending**
   - Compare multiple analysis windows
   - Detect changing access patterns

2. **Auto-Remediation**
   - Generate Azure CLI/PowerShell scripts
   - Approve/apply changes via API

3. **Machine Learning**
   - Anomaly detection in access patterns
   - Predictive role recommendations

4. **Advanced Reporting**
   - Power BI dashboard
   - Email/Teams notifications
   - Executive summaries

5. **Policy Integration**
   - Azure Policy for enforcement
   - Compliance reporting
   - Drift detection

---

## 📚 Documentation Files

- **README.md**: Complete documentation with architecture, deployment, troubleshooting
- **QUICKSTART.md**: 5-minute local test, 15-minute Azure deployment
- **PROJECT_SUMMARY.md**: This file - high-level overview

---

## ✅ Validation Checklist

- [x] Azure Function structure created
- [x] PowerShell modules implemented
- [x] Dynamic role matching working
- [x] Dual-source activity log support
- [x] Local testing script functional
- [x] Error handling comprehensive
- [x] JSON output formatted
- [x] Documentation complete
- [x] Custom role generator included
- [x] Sample test data provided

---

## 🤝 Contributing

To extend this project:

1. **Add static mappings** (optional optimization)
   - Create `mappings/common-operations.json`
   - Modify `RoleRecommendations.psm1` to check static first

2. **Enhance combination algorithm**
   - Implement smarter greedy selection
   - Add constraint satisfaction for max roles

3. **Support Management Groups**
   - Extend scope beyond subscriptions
   - Aggregate recommendations across hierarchy

---

## 📞 Support

For questions or issues:
- Review README.md troubleshooting section
- Check QUICKSTART.md for common scenarios
- Consult Azure documentation for RBAC and Activity Logs

---

**Project Status**: ✅ Complete and ready for deployment

**Last Updated**: 2026-06-11
