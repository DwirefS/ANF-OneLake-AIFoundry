// ============================================================================
// Azure AI Services Module
// Creates AI Services account and deploys GPT-4.1 + text-embedding-3-large models
// ============================================================================

@description('Azure region')
param location string

@description('Resource name prefix')
param prefix string

@description('User object ID for Cognitive Services OpenAI User role')
param userObjectId string

// ADDED: Parameter to skip RBAC assignment when deployer lacks User Access Administrator role
// Lab Lesson 4: Contributor role alone cannot create role assignments.
// Set to false if you only have Contributor (not Owner or UAA).
@description('Set to false to skip RBAC role assignment (requires User Access Administrator)')
param deployRbac bool = true

// --- AI Services Account ---
resource aiServices 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: '${prefix}-ai-services'
  location: location
  kind: 'AIServices'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publicNetworkAccess: 'Enabled'
    customSubDomainName: '${prefix}-ai-services'
  }
}

// --- GPT-4.1 Deployment (must deploy sequentially) ---
resource gpt41Deployment 'Microsoft.CognitiveServices/accounts/deployments@2024-10-01' = {
  parent: aiServices
  name: 'gpt-4.1'
  sku: {
    name: 'Standard'
    capacity: 10
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'gpt-4.1'
      version: '2025-04-14'
    }
  }
}

// --- Embedding Model Deployment (text-embedding-3-large — 3072 dims for multimodal RAG) ---
resource embeddingDeployment 'Microsoft.CognitiveServices/accounts/deployments@2024-10-01' = {
  parent: aiServices
  name: 'text-embedding-3-large'
  sku: {
    name: 'Standard'
    capacity: 10
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'text-embedding-3-large'
      version: '1'
    }
  }
  dependsOn: [
    gpt41Deployment
  ]
}

// --- Cognitive Services OpenAI User role assignment ---
// ORIGINAL (unconditional): Would fail if deployer lacks User Access Administrator role.
// resource openaiUserRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
//   name: guid(aiServices.id, userObjectId, 'CognitiveServicesOpenAIUser')
//   scope: aiServices
//   properties: {
//     roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd')
//     principalId: userObjectId
//     principalType: 'User'
//   }
// }
// MODIFIED: Made conditional with deployRbac parameter (Lab Lesson 4)
resource openaiUserRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (deployRbac) {
  name: guid(aiServices.id, userObjectId, 'CognitiveServicesOpenAIUser')
  scope: aiServices
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd')
    principalId: userObjectId
    principalType: 'User'
  }
}

output aiServicesName string = aiServices.name
output aiServicesId string = aiServices.id
output aiServicesEndpoint string = aiServices.properties.endpoint
output aiServicesPrincipalId string = aiServices.identity.principalId
#disable-next-line outputs-should-not-contain-secrets
output aiServicesKey string = aiServices.listKeys().key1
