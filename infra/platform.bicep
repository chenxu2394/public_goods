targetScope = 'resourceGroup'

@description('Azure region for the App Service plan.')
param location string = resourceGroup().location

@description('Name of the App Service plan shared by production and test.')
param appServicePlanName string

// Provision the baseline plan when absent, but never reconcile an existing
// plan. Azure remains authoritative for operational SKU changes.
@onlyIfNotExists()
resource appServicePlan 'Microsoft.Web/serverfarms@2024-11-01' = {
  name: appServicePlanName
  location: location
  kind: 'linux'
  sku: {
    name: 'F1'
    tier: 'Free'
    size: 'F1'
    family: 'F'
    capacity: 1
  }
  properties: {
    reserved: true
    perSiteScaling: false
    maximumElasticWorkerCount: 1
    zoneRedundant: false
    elasticScaleEnabled: false
  }
}

output appServicePlanId string = appServicePlan.id
output appServicePlanName string = appServicePlan.name
