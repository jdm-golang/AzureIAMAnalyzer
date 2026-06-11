# Azure OpenAI Setup Guide

This guide walks you through setting up Azure OpenAI Service (from Azure AI Foundry) to enable AI-enhanced features in the IAM Analyzer.

## Prerequisites

- Azure subscription with access to create Azure OpenAI resources
- Access to Azure AI Foundry (https://ai.azure.com/)
- Appropriate permissions (Contributor or Cognitive Services Contributor)

## Option 1: Setup via Azure AI Foundry (Recommended)

### Step 1: Access Azure AI Foundry
1. Navigate to https://ai.azure.com/
2. Sign in with your Azure credentials
3. Click **Create new project** or use existing project

### Step 2: Deploy a Model
1. In your project, go to **Deployments** → **Deploy model**
2. Select a model:
   - **Recommended**: `gpt-4` (best quality for analysis)
   - **Budget-friendly**: `gpt-35-turbo` (faster, lower cost)
3. Give your deployment a name (e.g., "gpt-4" or "iam-analyzer")
4. Configure:
   - Tokens per Minute (TPM) limit: 10K+ recommended
   - Enable content filtering if required
5. Click **Create**

### Step 3: Get Connection Details
1. Go to **Project settings** → **Keys and endpoint**
2. Note the following values:
   - **Endpoint**: `https://YOUR-RESOURCE-NAME.openai.azure.com/`
   - **API Key**: Copy one of the keys
   - **Deployment name**: The name you gave in Step 2

---

## Option 2: Setup via Azure Portal

### Step 1: Create Azure OpenAI Resource
```bash
# Create resource group (if needed)
az group create \
  --name rg-openai-iam \
  --location eastus

# Create Azure OpenAI resource
az cognitiveservices account create \
  --name openai-iam-analyzer \
  --resource-group rg-openai-iam \
  --kind OpenAI \
  --sku S0 \
  --location eastus
```

### Step 2: Deploy a Model
```bash
# Deploy gpt-4 model
az cognitiveservices account deployment create \
  --name openai-iam-analyzer \
  --resource-group rg-openai-iam \
  --deployment-name gpt-4 \
  --model-name gpt-4 \
  --model-version "0613" \
  --model-format OpenAI \
  --sku-capacity 10 \
  --sku-name Standard
```

### Step 3: Get Keys
```bash
# Get endpoint
az cognitiveservices account show \
  --name openai-iam-analyzer \
  --resource-group rg-openai-iam \
  --query "properties.endpoint" -o tsv

# Get API key
az cognitiveservices account keys list \
  --name openai-iam-analyzer \
  --resource-group rg-openai-iam \
  --query "key1" -o tsv
```

---

## Configuration

### For Local Testing

Create or update `local.settings.json`:
```json
{
  "IsEncrypted": false,
  "Values": {
    "AzureWebJobsStorage": "UseDevelopmentStorage=true",
    "FUNCTIONS_WORKER_RUNTIME": "powershell",
    "AZURE_OPENAI_ENDPOINT": "https://YOUR-RESOURCE-NAME.openai.azure.com/",
    "AZURE_OPENAI_API_KEY": "your-api-key-here",
    "AZURE_OPENAI_DEPLOYMENT_NAME": "gpt-4"
  }
}
```

### For Azure Function App

```bash
# Configure app settings
az functionapp config appsettings set \
  --name func-iam-analyzer \
  --resource-group rg-iam-analyzer \
  --settings \
    AZURE_OPENAI_ENDPOINT=https://YOUR-RESOURCE-NAME.openai.azure.com/ \
    AZURE_OPENAI_API_KEY=your-api-key-here \
    AZURE_OPENAI_DEPLOYMENT_NAME=gpt-4
```

**Best Practice**: Use Azure Key Vault for API keys in production:
```bash
# Store key in Key Vault
az keyvault secret set \
  --vault-name kv-iam-analyzer \
  --name azure-openai-api-key \
  --value "your-api-key"

# Reference in Function App
az functionapp config appsettings set \
  --name func-iam-analyzer \
  --resource-group rg-iam-analyzer \
  --settings \
    AZURE_OPENAI_API_KEY=@Microsoft.KeyVault(SecretUri=https://kv-iam-analyzer.vault.azure.net/secrets/azure-openai-api-key/)
```

---

## Testing the Connection

```powershell
# Test Azure OpenAI connectivity
$endpoint = "https://YOUR-RESOURCE-NAME.openai.azure.com/"
$apiKey = "your-api-key"
$deployment = "gpt-4"

$headers = @{
    "api-key" = $apiKey
    "Content-Type" = "application/json"
}

$body = @{
    messages = @(
        @{
            role = "user"
            content = "Hello, Azure OpenAI!"
        }
    )
    max_tokens = 50
} | ConvertTo-Json

$url = "$endpoint/openai/deployments/$deployment/chat/completions?api-version=2024-02-15-preview"

try {
    $response = Invoke-RestMethod -Uri $url -Method POST -Headers $headers -Body $body
    Write-Host "✅ Connection successful!" -ForegroundColor Green
    Write-Host "Response: $($response.choices[0].message.content)"
} catch {
    Write-Host "❌ Connection failed: $($_.Exception.Message)" -ForegroundColor Red
}
```

---

## Usage with IAM Analyzer

### Local Script
```powershell
# Set environment variables
$env:AZURE_OPENAI_ENDPOINT = "https://YOUR-RESOURCE-NAME.openai.azure.com/"
$env:AZURE_OPENAI_API_KEY = "your-api-key"
$env:AZURE_OPENAI_DEPLOYMENT_NAME = "gpt-4"

# Run with AI enhancements
.\Test-LocalRun.ps1 `
  -SubscriptionIds "YOUR-SUB-ID" `
  -EnableAIEnhancements `
  -IncludePatternAnalysis `
  -IncludeExecutiveSummary
```

### Azure Function (HTTP POST)
```bash
curl -X POST "https://${FUNCTION_NAME}.azurewebsites.net/api/AnalyzeIAM?code=${FUNCTION_KEY}" \
  -H "Content-Type: application/json" \
  -d '{
    "SubscriptionIds": ["YOUR-SUBSCRIPTION-ID"],
    "EnableAIEnhancements": true,
    "IncludePatternAnalysis": true,
    "IncludeExecutiveSummary": true
  }'
```

---

## Cost Estimation

### Pricing (as of 2024, check current pricing)
- **gpt-4** (8K context):
  - Input: ~$0.03 per 1K tokens
  - Output: ~$0.06 per 1K tokens
- **gpt-35-turbo** (4K context):
  - Input: ~$0.0015 per 1K tokens
  - Output: ~$0.002 per 1K tokens

### Estimated Costs per Analysis Run
Typical IAM analysis with 10 privileged identities:
- **Without AI**: $0
- **With Enhanced Explanations only**: ~$0.50-1.00
- **With Full AI (Explanations + Pattern Analysis + Exec Summary)**: ~$2.00-4.00

**Monthly estimate** (weekly runs, 5 subscriptions):
- Basic AI: ~$20-40/month
- Full AI: ~$80-160/month

---

## Troubleshooting

### Error: "Resource not found"
- Verify endpoint URL is correct (should end with `.openai.azure.com/`)
- Check deployment name matches exactly (case-sensitive)

### Error: "Access denied"
- Verify API key is correct
- Check Azure RBAC permissions on OpenAI resource
- Ensure resource is not blocked by network policies

### Error: "Rate limit exceeded"
- Increase TPM (Tokens Per Minute) quota on deployment
- Implement retry logic with exponential backoff
- Consider throttling concurrent requests

### No AI Output in Results
- Check if environment variables are set correctly
- Look for warning messages in console output
- Verify graceful degradation is working (analysis continues without AI)

---

## Security Best Practices

1. **Never commit API keys** to source control
2. **Use Key Vault** for production deployments
3. **Rotate keys regularly** (90 days recommended)
4. **Monitor usage** via Azure Portal to detect anomalies
5. **Enable content filtering** if analyzing sensitive workloads
6. **Restrict network access** using Private Endpoints if needed

---

## Additional Resources

- [Azure OpenAI Documentation](https://learn.microsoft.com/azure/ai-services/openai/)
- [Azure AI Foundry](https://ai.azure.com/)
- [Model Pricing](https://azure.microsoft.com/pricing/details/cognitive-services/openai-service/)
- [Responsible AI Guidelines](https://learn.microsoft.com/azure/ai-services/openai/concepts/content-filter)
