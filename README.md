# Azure Linux VM with password authentication — ARM and GitHub Actions

## 1. Architecture
VNet → subnet → NIC → VM. The NIC references a Standard public IP and an NSG allowing SSH only from your IPv4 /32. Ubuntu uses password authentication over SSH, not SSH keys. This is a separate lab resource group to avoid changing your previous VM. The template creates five top-level resources plus the managed OS disk and subnet. Resource group and identity are bootstrapped separately.

## 2. Prerequisites
Azure CLI, Git, VS Code, GitHub private repository, Azure subscription with quota for Standard_B2s in Sweden Central. Your personal identity needs resource group creation, application registration and role assignment permissions. Register Microsoft.Compute and Microsoft.Network at subscription scope if necessary.

```powershell
az login
az account list -o table
az account set --subscription "YOUR-SUBSCRIPTION-ID"
az vm list-skus -l swedencentral --size Standard_B2s --all -o table
```

## 3. Bootstrap manually (recommended for learning)
```powershell
az group create -n femi-vm-password-rg -l swedencentral --tags Owner=Femi CostCenter=Lab Environment=Development
$sub = az account show --query id -o tsv
$scope = "/subscriptions/$sub/resourceGroups/femi-vm-password-rg"
az ad sp create-for-rbac --name femi-vm-github --role Contributor --scopes $scope
```
Map appId to clientId, password to clientSecret, tenant to tenantId; add subscriptionId. Never commit or share the output. Alternatively run `./scripts/bootstrap.ps1 -SubscriptionId YOUR-SUBSCRIPTION-ID` in PowerShell instead of the manual bootstrap. It copies credentials to clipboard. Clear clipboard after use. Allow time for RBAC propagation.

## 4. Password and network configuration
Generate a unique random password of 20 or more characters using a password manager. Azure Linux VM passwords must be 12–72 characters and meet complexity requirements (use uppercase, lowercase, digits and symbols). Do not use your personal password or commit it to Git. Find your public IPv4 address using your network administrator or a trusted IP lookup. Append /32. Do not use 0.0.0.0/0.

## 5. GitHub configuration
Create a private empty repository. Settings > Secrets and variables > Actions > Secrets: add AZURE_CREDENTIALS with JSON below (replace placeholders).
```json
{"clientId":"APP-ID","clientSecret":"SECRET-VALUE","tenantId":"TENANT-ID","subscriptionId":"SUBSCRIPTION-ID"}
```
Under Secrets add VM_ADMIN_PASSWORD with your generated password (plain value, no JSON or surrounding quotes). Under Variables add SSH_SOURCE_CIDR (your IPv4/32). The parameter file intentionally omits adminPassword and sshSourceCidr because the workflow supplies them separately. The service principal secret and VM password are different credentials.

## 6. Study the template
The adminPassword parameter is secureString, osProfile.adminPassword references it, and linuxConfiguration.disablePasswordAuthentication is false. No SSH public key is required. Read parameters first, then variables, then resources. Each network resource uses resourceId() to refer to another resource. dependsOn ensures the NIC waits for VNet, NSG and public IP; the VM waits for the NIC. Outputs return VM name and public IP. The NSG is attached to the NIC. The parameter file supplies environment values. Change VM size there if quota requires it.

## 7. Validate locally (PowerShell)
```powershell
$cred = Get-Credential -UserName adminuser -Message "Enter your VM password"
$password = $cred.GetNetworkCredential().Password
$cidr = "YOUR-PUBLIC-IP/32"
az deployment group validate -g femi-vm-password-rg --template-file infrastructure/azuredeploy.json --parameters "@infrastructure/azuredeploy.parameters.json" "adminPassword=$password" "sshSourceCidr=$cidr"
```
Replace validate with what-if to preview (while the password variable is available). Afterwards run `Remove-Variable password,cred`. Do not use CLI debug logging with secrets. Do not deploy locally if you want GitHub to perform the deployment.

## 8. Push and run
From the extracted project root:
```powershell
git init -b main
git add .
git commit -m "Add ARM VM deployment"
git remote add origin https://github.com/YOUR-USERNAME/YOUR-REPO.git
git push -u origin main
```
GitHub > Actions > Deploy Azure Linux VM with Password > Run workflow. Manual trigger is intentional to avoid accidental costs. Checkout fetches files; azure/login authenticates; the Bash step validates, previews and deploys. What-if is a preview, not an approval gate. Azure Login handles post-job cleanup.

## 9. Verify and connect
```powershell
az vm list -g femi-vm-password-rg -d -o table
az network public-ip show -g femi-vm-password-rg -n femi-vm-pip --query ipAddress -o tsv
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password adminuser@YOUR-VM-PUBLIC-IP
```
Verify the SSH host fingerprint before accepting. Enter your VM password when prompted; characters will not appear as you type. Inside Ubuntu run `hostname`, `cat /etc/os-release`, `ip addr`, and `lsblk`.

## 10. Troubleshooting
- Login failure: expand Login to Azure; check secret JSON, tenantId, secret expiry and role scope. Rotate any exposed secret.
- SKU unavailable: check region/quota and change vmSize in parameter file.
- Policy denied: inspect policy details; tags on implicit child resources/disks may require additional policy-compatible configuration.
- SSH timeout: check your current public IP, NSG and VM power state. Update repository variable and rerun if IP changes.
- AuthorizationFailed: check role scope and propagation. Provider registration may require a subscription administrator.

## 11. Practice independently
1. Add a parameter for VNet address space and subnet prefix; update the parameter file.
2. Add a second subnet and output the VNet ID.
3. Separate validation and deployment into named workflow steps. Explain why manual triggering is safer for a lab.
4. Add a tag and redeploy; verify the VM is not duplicated. Do not change immutable VM settings blindly.

## 12. Cleanup and costs
VM compute, managed disks, public IP and outbound traffic can cost money. Deallocate when idle (disk and IP charges may continue).
```powershell
az vm deallocate -g femi-vm-password-rg -n femi-linux-pwd-vm
az group delete -n femi-vm-password-rg --yes
```
Delete only the dedicated lab group. If the identity is dedicated to this project, delete its app registration using `az ad app delete --id YOUR-CLIENT-ID` and remove GitHub secrets and variables. Remove VM_ADMIN_PASSWORD from GitHub when finished.

## References
- https://learn.microsoft.com/en-us/azure/templates/microsoft.compute/virtualmachines
- https://learn.microsoft.com/en-us/azure/templates/microsoft.network/networkinterfaces
- https://learn.microsoft.com/en-us/azure/azure-resource-manager/templates/overview
- https://github.com/Azure/login
- https://docs.github.com/en/actions

This project was syntax-checked locally, not deployed to Azure. Password authentication is for this lab; SSH keys are preferable for production. Availability, quota and policies must be checked in your subscription. Client-secret authentication is for learning; prefer OIDC for production.
