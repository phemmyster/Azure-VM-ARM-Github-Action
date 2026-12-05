param([Parameter(Mandatory=$true)][string]$SubscriptionId)
$ErrorActionPreference = 'Stop'
az account set --subscription $SubscriptionId
if ($LASTEXITCODE -ne 0) { throw 'Subscription selection failed' }
az group create -n femi-vm-password-rg -l swedencentral --tags Owner=Femi CostCenter=Lab Environment=Development -o none
if ($LASTEXITCODE -ne 0) { throw 'Resource group creation failed' }
$scope = "/subscriptions/$SubscriptionId/resourceGroups/femi-vm-password-rg"
$sp = az ad sp create-for-rbac --name "femi-vm-github-$([guid]::NewGuid().ToString().Substring(0,8))" --role Contributor --scopes $scope -o json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $sp.password) { throw 'Service principal creation failed' }
@{clientId=$sp.appId;clientSecret=$sp.password;tenantId=$sp.tenant;subscriptionId=$SubscriptionId} | ConvertTo-Json | Set-Clipboard
Write-Host 'Credentials copied to clipboard. Paste into AZURE_CREDENTIALS, then clear clipboard.'
Write-Host "Application ID: $($sp.appId)"
