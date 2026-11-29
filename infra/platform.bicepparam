using './platform.bicep'

var config = loadJsonContent('deployment.config.json')

param location = config.location
param appServicePlanName = config.appServicePlanName
