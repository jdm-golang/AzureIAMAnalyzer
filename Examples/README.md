# Example Outputs

This directory contains sample outputs from the Azure IAM Analyzer.

## Files

### AI-Enhanced-Output-Example.json
**Full AI-enhanced analysis** with all features enabled:
- ✅ Enhanced explanations for each recommendation
- ✅ Risk assessment (current vs. mitigated)
- ✅ Step-by-step implementation guidance
- ✅ Validation checklists
- ✅ Pattern analysis with anomaly detection
- ✅ Executive summary

This example shows analysis of 2 identities:
1. **john.doe@company.com** - Active user with Contributor role (should be Storage Blob Data Contributor)
2. **app-data-processor** - Unused service principal with Owner role (should be removed)

### How This Was Generated

📘 **See [../AZURE_OPENAI_SETUP.md](../AZURE_OPENAI_SETUP.md) for Azure OpenAI setup instructions**

```powershell
# Set Azure OpenAI configuration
$env:AZURE_OPENAI_ENDPOINT = "https://your-resource.openai.azure.com/"
$env:AZURE_OPENAI_API_KEY = "your-api-key"
$env:AZURE_OPENAI_DEPLOYMENT_NAME = "gpt-4"

# Run with full AI features
.\Test-LocalRun.ps1 `
  -SubscriptionIds "12345678-1234-1234-1234-123456789012" `
  -AnalysisWindowDays 90 `
  -EnableAIEnhancements `
  -IncludePatternAnalysis `
  -IncludeExecutiveSummary
```

### Output Structure with AI Enhancements

```
results[].recommendations[]:
  - Standard fields (PrincipalId, CurrentRoles, ActionsPerformed, etc.)
  - AIEnhancedExplanation:
      - summary: Natural language overview
      - reasoning: Why this recommendation makes sense
      - riskAssessment:
          - currentRisk: Description of current exposure
          - mitigatedRisk: Risk after implementing recommendation
          - impactLevel: Operational impact assessment
      - implementationSteps: Step-by-step instructions
      - validationChecklist: Post-implementation verification
  - patternAnalysis:
      - accessPattern: Time-based activity description
      - anomalies: Unusual events detected
      - temporalTrends: Usage patterns over time
      - confidence: AI confidence in analysis

executiveSummary:
  - overallRiskLevel: High/Medium/Low
  - criticalFindings: Count of high-priority issues
  - identitiesAnalyzed: Total count
  - recommendations: Executive-level summary
  - estimatedRiskReduction: Quantified improvement
  - priorityActions: Ordered list of next steps
  - executiveContext: Business justification
  - estimatedEffort: Implementation time estimate
  - complianceImpact: Regulatory framework alignment
```

## Cost Estimate for This Output

With OpenAI GPT-4:
- 2 enhanced recommendations: ~$0.02-0.04
- 2 pattern analyses: ~$0.04-0.08
- 1 executive summary: ~$0.04-0.06
- **Total**: ~$0.10-0.18 per run

## Without AI Enhancements

For comparison, here's what you get without AI features (algorithmic only):

```json
{
  "status": "success",
  "results": [{
    "recommendations": [{
      "PrincipalName": "john.doe@company.com",
      "CurrentRoles": ["Contributor"],
      "RecommendationType": "Replace",
      "RecommendedRoles": [{
        "RoleName": "Storage Blob Data Contributor",
        "Coverage": 87.5,
        "Strategy": "SingleRole"
      }]
    }]
  }]
}
```

AI features add:
- 📝 Human-readable explanations
- ⚠️ Risk context and business justification
- 📋 Implementation guidance
- 🔍 Behavioral insights
- 👔 Executive summaries

## When to Use AI Enhancements

**Use AI features when:**
- Presenting to non-technical stakeholders (executives, auditors)
- Need detailed implementation guidance
- Want to detect unusual access patterns
- Require compliance justification
- Building security awareness training

**Skip AI features when:**
- Running automated batch analyses
- Cost-sensitive scenarios
- Offline/air-gapped environments
- Raw data processing pipelines
- Programmatic consumption only

## Graceful Degradation

If `OPENAI_API_KEY` is not set, the analyzer works normally and returns standard algorithmic recommendations without the AI-enhanced fields. No errors, just fewer insights.
