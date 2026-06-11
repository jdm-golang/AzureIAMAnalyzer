# Quick Start Guide

## Local Testing (5 minutes)

### 1. Prerequisites
```powershell
# Install Azure PowerShell (if not already installed)
Install-Module -Name Az -Repository PSGallery -Force

# Login to Azure
Connect-AzAccount
```

### 2. Run Analysis
```powershell
# Navigate to project directory
cd AzureIAMAnalyzer

# Run against single subscription
.\Test-LocalRun.ps1 -SubscriptionIds "YOUR-SUBSCRIPTION-ID"

# Or with custom window
.\Test-LocalRun.ps1 `
  -SubscriptionIds "YOUR-SUBSCRIPTION-ID" `
  -AnalysisWindowDays 30
```

### 3. Review Output
```powershell
# Output saved as: IAM-Analysis-YYYYMMDD-HHMMSS.json
# Open in your favorite JSON viewer or:
Get-Content .\IAM-Analysis-*.json | ConvertFrom-Json | ConvertTo-Json -Depth 10
```

---

## Azure Deployment (15 minutes)

### 1. Create Function App
```bash
# Set variables
RG_NAME="rg-iam-analyzer"
LOCATION="eastus"
STORAGE_NAME="stiamanalyzer$(date +%s)"
FUNCTION_NAME="func-iam-analyzer-$(date +%s)"

# Create resources
az group create --name $RG_NAME --location $LOCATION

az storage account create \
  --name $STORAGE_NAME \
  --resource-group $RG_NAME \
  --sku Standard_LRS

az functionapp create \
  --name $FUNCTION_NAME \
  --resource-group $RG_NAME \
  --storage-account $STORAGE_NAME \
  --runtime powershell \
  --runtime-version 7.4 \
  --functions-version 4 \
  --os-type Windows
```

### 2. Enable Managed Identity & Assign Permissions
```bash
# Enable identity
az functionapp identity assign \
  --name $FUNCTION_NAME \
  --resource-group $RG_NAME

# Get principal ID
PRINCIPAL_ID=$(az functionapp identity show \
  --name $FUNCTION_NAME \
  --resource-group $RG_NAME \
  --query principalId -o tsv)

# Assign Reader role (replace with your subscription ID)
az role assignment create \
  --assignee $PRINCIPAL_ID \
  --role "Reader" \
  --scope "/subscriptions/YOUR-SUBSCRIPTION-ID"
```

### 3. Deploy Code
```bash
cd AzureIAMAnalyzer
func azure functionapp publish $FUNCTION_NAME
```

### 4. Get Function URL
```bash
# Get function key
FUNCTION_KEY=$(az functionapp keys list \
  --name $FUNCTION_NAME \
  --resource-group $RG_NAME \
  --query functionKeys.default -o tsv)

echo "Function URL:"
echo "https://${FUNCTION_NAME}.azurewebsites.net/api/AnalyzeIAM?code=${FUNCTION_KEY}"
```

### 5. Test Function
```bash
# Test with curl
curl -X POST "https://${FUNCTION_NAME}.azurewebsites.net/api/AnalyzeIAM?code=${FUNCTION_KEY}" \
  -H "Content-Type: application/json" \
  -d '{
    "SubscriptionIds": ["YOUR-SUBSCRIPTION-ID"],
    "AnalysisWindowDays": 90
  }'
```

---

## Common Scenarios

### Scenario 1: Weekly Security Review
```powershell
# Run against all subscriptions with 7-day window
$allSubs = Get-AzSubscription | Select-Object -ExpandProperty Id
.\Test-LocalRun.ps1 -SubscriptionIds $allSubs -AnalysisWindowDays 7
```

### Scenario 2: Quarterly Audit (with Log Analytics)
```powershell
.\Test-LocalRun.ps1 `
  -SubscriptionIds "YOUR-SUB-ID" `
  -AnalysisWindowDays 90 `
  -LogAnalyticsWorkspaceId "YOUR-WORKSPACE-ID"
```

### Scenario 3: Automated Scheduled Run
```yaml
# Azure DevOps Pipeline / GitHub Actions
steps:
  - task: AzurePowerShell@5
    inputs:
      azureSubscription: 'YOUR-SERVICE-CONNECTION'
      ScriptType: 'FilePath'
      ScriptPath: 'AzureIAMAnalyzer/Test-LocalRun.ps1'
      ScriptArguments: '-SubscriptionIds "$(SUBSCRIPTION_ID)" -AnalysisWindowDays 30'
```

### Scenario 4: AI-Enhanced Analysis (Requires Azure OpenAI)
```powershell
# Set Azure OpenAI configuration
$env:AZURE_OPENAI_ENDPOINT = "https://your-resource.openai.azure.com/"
$env:AZURE_OPENAI_API_KEY = "your-api-key"
$env:AZURE_OPENAI_DEPLOYMENT_NAME = "gpt-4"

# Basic AI enhancements (explanations only)
.\Test-LocalRun.ps1 `
  -SubscriptionIds "YOUR-SUB-ID" `
  -EnableAIEnhancements

# Full AI features (explanations + pattern analysis + executive summary)
.\Test-LocalRun.ps1 `
  -SubscriptionIds "YOUR-SUB-ID" `
  -EnableAIEnhancements `
  -IncludePatternAnalysis `
  -IncludeExecutiveSummary

# Via Azure Function (POST)
curl -X POST "https://${FUNCTION_NAME}.azurewebsites.net/api/AnalyzeIAM?code=${FUNCTION_KEY}" \
  -H "Content-Type: application/json" \
  -d '{
    "SubscriptionIds": ["YOUR-SUBSCRIPTION-ID"],
    "EnableAIEnhancements": true,
    "IncludePatternAnalysis": true,
    "IncludeExecutiveSummary": true
  }'
```

**What AI Enhancements Provide:**
- 🧠 **Enhanced Explanations**: Natural language justification for each recommendation
- ⚠️ **Risk Assessment**: Current vs. mitigated risk analysis
- 📋 **Implementation Steps**: Step-by-step guidance with validation checkpoints
- 🔍 **Pattern Analysis**: Anomaly detection and temporal trends per identity
- 👔 **Executive Summary**: C-level overview of findings and priority actions

---

## Interpreting Results

### High Confidence Recommendations ✅
```json
{
  "RecommendationType": "Replace",
  "RecommendedRoles": [{
    "RoleName": "Storage Blob Data Contributor",
    "Coverage": 100,
    "Strategy": "SingleRole"
  }],
  "ConfidenceLevel": "High"
}
```
**Action**: Implement immediately - perfect match found

### No Activity Detected ⚠️
```json
{
  "RecommendationType": "NoActivity",
  "ActivityFound": false,
  "RecommendedAction": "Consider removing unused privileged role"
}
```
**Action**: Investigate with user, likely safe to remove

### Custom Role Needed 🔧
```json
{
  "RecommendationType": "CustomRole",
  "ActionsPerformed": ["Microsoft.Compute/...", "Microsoft.Network/..."]
}
```
**Action**: Create custom role with specific actions listed

---

## Troubleshooting

### Issue: "Access Denied" errors
**Solution**: Ensure managed identity has Reader role:
```bash
az role assignment list --assignee $PRINCIPAL_ID
```

### Issue: "No activity data"
**Solution**: Check Activity Log diagnostic settings:
```bash
az monitor diagnostic-settings list --resource "/subscriptions/YOUR-SUB-ID"
```

### Issue: Function timeout
**Solution**: Increase timeout in host.json:
```json
{
  "functionTimeout": "00:15:00"
}
```

---

## Next Steps

1. ✅ Review generated recommendations
2. ✅ Validate with identity owners
3. ✅ Test role changes in non-production first
4. ✅ Implement changes via Azure Portal or script:
   ```powershell
   # Remove old role
   Remove-AzRoleAssignment -ObjectId "USER-ID" -RoleDefinitionName "Contributor" -Scope "/subscriptions/SUB-ID"
   
   # Add new granular role
   New-AzRoleAssignment -ObjectId "USER-ID" -RoleDefinitionName "Storage Blob Data Contributor" -Scope "/subscriptions/SUB-ID"
   ```
5. ✅ Re-run analyzer to verify improvements
