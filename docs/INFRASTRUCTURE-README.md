# Infrastructure Repository

**Infrastructure as Code (IaC) for Azure Workload Identity with Full Isolation Strategy**

This repository manages Azure infrastructure for microservices deployed in AKS using Terraform. It implements the Full Isolation Strategy where each service in each environment gets its own dedicated Managed Identity with granular permissions.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Repository Structure](#repository-structure)
- [Terraform State Management](#terraform-state-management)
- [Prerequisites](#prerequisites)
- [Getting Started](#getting-started)
- [Adding a New Service](#adding-a-new-service)
- [Workflow](#workflow)
- [CI/CD Integration](#cicd-integration)
- [Troubleshooting](#troubleshooting)
- [Best Practices](#best-practices)

---

## Architecture Overview

### Separation of Concerns

```
┌─────────────────────────────────────────────────────────────┐
│              INFRASTRUCTURE REPO (this repo)                │
│                     Terraform + State                       │
│                                                             │
│  Manages:                                                   │
│  ✓ Managed Identities (MI)                                  │
│  ✓ Federated Identity Credentials (FIC)                     │
│  ✓ Azure RBAC Role Assignments                              │
│  ✓ Kubernetes ServiceAccounts                               │
│                                                             │
│  State: Azure Storage Account (remote backend)              │
└──────────────────┬──────────────────────────────────────────┘
                   │
                   │ Creates infrastructure BEFORE app deployment
                   │
                   ↓
┌─────────────────────────────────────────────────────────────┐
│                    GITOPS REPO                              │
│                                                             │
│  Manages:                                                   │
│  ✓ Helm Charts                                              │
│  ✓ Application Configuration                                │
│  ✓ Deployment Manifests                                     │
│                                                             │
│  References: serviceAccountName (already exists in K8s)     │
└──────────────────┬──────────────────────────────────────────┘
                   │
                   │ Deploys application
                   ↓
              ┌─────────┐
              │   AKS   │
              └─────────┘
```

### Full Isolation Model

**Environment Isolation:**

- 4 Resource Groups: `rg-dev`, `rg-staging`, `rg-pre`, `rg-prod`
- 4 AKS Clusters: `aks-dev`, `aks-staging`, `aks-pre`, `aks-prod`
- 4 Key Vaults: `kv-dev`, `kv-staging`, `kv-pre`, `kv-prod`
- 4 Storage Accounts (application data): `sadev`, `sastaging`, `sapre`, `saprod`
- 4 Storage Accounts (Terraform state): `tfstatedev`, `tfstatestaging`, `tfstatepre`, `tfstateprod`

**Service Isolation:**

- Each service × each environment = unique Managed Identity
- Example: 20 services × 4 environments = 80 Managed Identities

---

## Repository Structure

```
infra-workload-identity/
├── README.md                           # This file
├── .gitignore                          # Ignore .terraform/, *.tfstate, etc.
│
├── terraform/
│   ├── backend-setup/                  # One-time setup for state storage
│   │   ├── main.tf                     # Creates Storage Account for state
│   │   ├── variables.tf
│   │   └── README.md
│   │
│   ├── modules/
│   │   ├── workload-identity/          # Reusable module
│   │   │   ├── main.tf                 # MI, FIC, Role Assignments, SA
│   │   │   ├── variables.tf
│   │   │   ├── outputs.tf
│   │   │   └── README.md
│   │   │
│   │   └── aks-namespace/              # Namespace creation (optional)
│   │       ├── main.tf
│   │       └── variables.tf
│   │
│   ├── environments/
│   │   ├── dev/
│   │   │   ├── backend.tf              # Remote state config (Azure Storage)
│   │   │   ├── main.tf                 # Provider config, data sources
│   │   │   ├── services.tf             # Service identity definitions
│   │   │   ├── terraform.tfvars        # Environment-specific values
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   │
│   │   ├── staging/
│   │   │   ├── backend.tf              # Separate state file
│   │   │   ├── main.tf
│   │   │   ├── services.tf
│   │   │   ├── terraform.tfvars
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   │
│   │   ├── pre/
│   │   │   └── ... (same structure)
│   │   │
│   │   └── prod/
│   │       └── ... (same structure)
│   │
│   └── shared/
│       ├── aks-oidc-issuers.tf.example # Reference for OIDC issuer retrieval
│       └── README.md
│
├── scripts/
│   ├── init-environment.sh             # Initialize Terraform for environment
│   ├── validate-all.sh                 # Validate all environments
│   ├── plan-all.sh                     # Plan all environments
│   └── export-outputs.sh               # Export outputs for GitOps sync
│
├── docs/
│   ├── ARCHITECTURE.md                 # Detailed architecture
│   ├── ADDING-SERVICES.md              # Step-by-step guide
│   ├── STATE-MANAGEMENT.md             # State backend details
│   └── DISASTER-RECOVERY.md            # DR procedures
│
└── .github/
    └── workflows/
        ├── terraform-plan.yml          # PR validation
        ├── terraform-apply-dev.yml     # Auto-apply to dev
        ├── terraform-apply-prod.yml    # Manual approval for prod
        └── state-backup.yml            # State backup automation
```

---

## Terraform State Management

### State Storage Architecture

**Terraform state follows Full Isolation Strategy:**

- ✅ **Separate Storage Account per environment** - complete isolation
- ✅ **Remote backend** - not in Git repository
- ✅ **State locking** - prevents concurrent modifications
- ✅ **Encryption at rest** - Azure Storage encryption
- ✅ **Versioning** - blob versioning enabled
- ✅ **Environment isolation** - dev state physically separated from prod

### State Storage Structure (Full Isolation)

```
DEV Environment (rg-dev)
└── Storage Account: tfstatedev or sadevtfstate
    ├── Container: tfstate
    │   └── terraform.tfstate           # Only dev infrastructure
    └── Container: tfstate-backups
        └── versioned snapshots

STAGING Environment (rg-staging)
└── Storage Account: tfstatestaging or sastagingstate
    ├── Container: tfstate
    │   └── terraform.tfstate           # Only staging infrastructure
    └── Container: tfstate-backups

PRE Environment (rg-pre)
└── Storage Account: tfstatepre or saprestate
    ├── Container: tfstate
    │   └── terraform.tfstate           # Only pre infrastructure
    └── Container: tfstate-backups

PROD Environment (rg-prod)
└── Storage Account: tfstateprod or saprodstate
    ├── Container: tfstate
    │   └── terraform.tfstate           # Only prod infrastructure
    └── Container: tfstate-backups
```

**Architecture Decision: Per-Environment Storage Accounts**

This approach aligns with Full Isolation Strategy:

- ✅ Complete separation: dev state cannot be accessed from prod
- ✅ Independent RBAC: different permissions per environment
- ✅ Blast radius: compromise of dev state doesn't affect prod
- ✅ Independent lifecycle: can delete dev SA without affecting prod
- ✅ Compliance: meets segregation requirements

### Backend Configuration (Per-Environment Storage Accounts)

**Each environment has its own dedicated Storage Account and backend configuration:**

```hcl
# terraform/environments/dev/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-dev"              # Dev RG
    storage_account_name = "tfstatedev"          # Dev-specific SA
    container_name       = "tfstate"
    key                  = "terraform.tfstate"   # Same name in each env
    use_azuread_auth     = true
  }
}

# terraform/environments/staging/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-staging"          # Staging RG
    storage_account_name = "tfstatestaging"      # Staging-specific SA
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}

# terraform/environments/pre/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-pre"              # Pre RG
    storage_account_name = "tfstatepre"          # Pre-specific SA
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}

# terraform/environments/prod/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-prod"             # Prod RG
    storage_account_name = "tfstateprod"         # Prod-specific SA
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}
```

**Key points:**

- ✅ **Separate Storage Account per environment** - complete isolation
- ✅ **State in same Resource Group as resources** - logical grouping
- ✅ **Different RBAC per environment** - Platform team may have full access to dev state, read-only to prod state
- ✅ **Independent lifecycle** - can delete dev without touching prod
- ✅ **State locking per environment** - no cross-environment conflicts
- ✅ **Azure AD authentication** - no storage keys in code
- ✅ **Consistent naming** - `tfstate{env}` pattern

### One-Time State Backend Setup (Per Environment)

**Two approaches for creating state Storage Accounts:**

#### Approach 1: Manual Creation (Recommended for initial setup)

Create dedicated Storage Account in each environment's Resource Group:

```bash
# Set variables
SUBSCRIPTION_ID="<your-subscription-id>"
az account set --subscription "$SUBSCRIPTION_ID"

# DEV state storage
az storage account create \
  --name tfstatedev \
  --resource-group rg-dev \
  --location westeurope \
  --sku Standard_LRS \
  --kind StorageV2 \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false

az storage container create \
  --name tfstate \
  --account-name tfstatedev \
  --auth-mode login

# Enable versioning
az storage account blob-service-properties update \
  --account-name tfstatedev \
  --resource-group rg-dev \
  --enable-versioning true

# STAGING state storage
az storage account create \
  --name tfstatestaging \
  --resource-group rg-staging \
  --location westeurope \
  --sku Standard_LRS \
  --kind StorageV2 \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false

az storage container create \
  --name tfstate \
  --account-name tfstatestaging \
  --auth-mode login

az storage account blob-service-properties update \
  --account-name tfstatestaging \
  --resource-group rg-staging \
  --enable-versioning true

# Repeat for PRE and PROD...
```

#### Approach 2: Terraform-managed (Alternative)

Use `terraform/backend-setup/` to create all state Storage Accounts:

```bash
cd terraform/backend-setup
terraform init
terraform apply

# Creates:
# - tfstatedev in rg-dev
# - tfstatestaging in rg-staging
# - tfstatepre in rg-pre
# - tfstateprod in rg-prod
```

**Note:** This creates a "chicken and egg" situation - where does backend-setup store its state? 
Options:

1. Store backend-setup state locally (commit to Git with encryption)
2. Use separate minimal SA for bootstrap only
3. Manual creation (Approach 1) - **RECOMMENDED**

---

## Prerequisites

### Required Tools

- **Terraform** >= 1.6.0
- **Azure CLI** >= 2.50.0
- **kubectl** >= 1.28
- **Git**

### Required Permissions

**Azure:**

- `Owner` or `Contributor` role on subscription (to create resources)
- `User Access Administrator` (to assign RBAC roles)
- Permission to create App Registrations (for CI/CD)

**AKS:**

- `Azure Kubernetes Service Cluster Admin` role
- Access to all clusters (dev, staging, pre, prod)

### Azure Resources (must exist before running Terraform)

- ✅ 4 Resource Groups (rg-dev, rg-staging, rg-pre, rg-prod)
- ✅ 4 AKS Clusters with OIDC Issuer enabled
- ✅ 4 Key Vaults
- ✅ 4 Storage Accounts

---

## Getting Started

### Step 1: Clone Repository

```bash
git clone https://github.com/your-org/infra-workload-identity.git
cd infra-workload-identity
```

### Step 2: Setup State Storage Accounts (One-Time Per Environment)

Create dedicated Storage Account for Terraform state in each environment:

```bash
# Login to Azure
az login
az account set --subscription "<your-subscription-id>"

# Create state storage for DEV
az storage account create \
  --name tfstatedev \
  --resource-group rg-dev \
  --location westeurope \
  --sku Standard_LRS \
  --allow-blob-public-access false

az storage container create \
  --name tfstate \
  --account-name tfstatedev \
  --auth-mode login

az storage account blob-service-properties update \
  --account-name tfstatedev \
  --resource-group rg-dev \
  --enable-versioning true

# Repeat for STAGING, PRE, PROD with respective names:
# tfstatestaging in rg-staging
# tfstatepre in rg-pre
# tfstateprod in rg-prod
```

### Step 3: Verify Backend Configuration

Each environment should have its own backend pointing to its own Storage Account:

```hcl
# terraform/environments/dev/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-dev"
    storage_account_name = "tfstatedev"
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}

# terraform/environments/staging/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-staging"
    storage_account_name = "tfstatestaging"
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}

# terraform/environments/prod/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-prod"
    storage_account_name = "tfstateprod"
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}
```

**Benefits of per-environment Storage Accounts:**

- ✅ Complete state isolation - dev team cannot access prod state
- ✅ Independent RBAC - granular permissions per environment
- ✅ Blast radius minimization - state corruption isolated to one environment
- ✅ Compliance - meets data segregation requirements
- ✅ Lifecycle independence - can delete dev without affecting prod
- ✅ Consistent with Full Isolation Strategy

### Step 4: Initialize Terraform (Per Environment)

```bash
# DEV environment
cd terraform/environments/dev
terraform init

# Verify state backend
terraform state list  # Should be empty initially

# Do the same for staging, pre, prod
```

### Step 5: Configure AKS Credentials

```bash
# Get AKS credentials for Terraform to create ServiceAccounts
az aks get-credentials --resource-group rg-dev --name aks-dev --context dev
az aks get-credentials --resource-group rg-staging --name aks-staging --context staging
az aks get-credentials --resource-group rg-pre --name aks-pre --context pre
az aks get-credentials --resource-group rg-prod --name aks-prod --context prod

# Verify
kubectl config get-contexts
```

### Step 6: Review and Apply (DEV first)

```bash
cd terraform/environments/dev

# Review what will be created
terraform plan

# Apply changes
terraform apply

# Verify in Azure Portal and K8s
kubectl get sa -n dev
az identity list --resource-group rg-dev -o table
```

---

## Adding a New Service

### Step-by-Step Guide

#### 1. Add Service Definition to Terraform

Edit `terraform/environments/dev/services.tf`:

```hcl
# Add new service identity
module "new_service_identity" {
  source = "../../modules/workload-identity"
  
  service_name       = "new-service"
  environment        = "dev"
  resource_group     = data.azurerm_resource_group.dev.name
  aks_oidc_issuer    = data.azurerm_kubernetes_cluster.dev.oidc_issuer_url
  namespace          = "dev"
  key_vault_id       = data.azurerm_key_vault.dev.id
  storage_account_id = data.azurerm_storage_account.dev.id
  
  # Optional: Custom role assignments
  additional_roles = [
    {
      scope = data.azurerm_resource_group.dev.id
      role  = "Reader"
    }
  ]
}

# Add output
output "new_service_client_id" {
  value       = module.new_service_identity.client_id
  description = "Managed Identity Client ID for new-service (dev)"
}
```

#### 2. Commit Infrastructure Change

```bash
git add terraform/environments/dev/services.tf
git commit -m "infra(dev): add workload identity for new-service"
git push origin main
```

#### 3. Apply Infrastructure Changes

```bash
cd terraform/environments/dev

# Review changes
terraform plan

# Apply (creates MI, FIC, Role Assignments, ServiceAccount)
terraform apply

# Verify
kubectl get sa new-service-sa -n dev -o yaml
az identity show -n new-service-dev-mi -g rg-dev
```

#### 4. Deploy Application via GitOps

Now that infrastructure exists, deploy the application:

```bash
cd ../../../gitops/apps/new-service

# Create values-dev.yaml
cat > values-dev.yaml << EOF
java-service:
  replicaCount: 1
  fullnameOverride: "new-service"
  image:
    repository: "acr.io/new-service"
    tag: "latest"
  serviceAccountName: "new-service-sa"  # ← Already exists!
  env:
    - name: AZURE_KEYVAULT_URL
      value: "https://kv-dev.vault.azure.net"
EOF

git add values-dev.yaml
git commit -m "feat: add new-service deployment config (dev)"
git push origin main
```

#### 5. Repeat for Other Environments

```bash
# Add to staging
cd terraform/environments/staging
# Edit services.tf (add new_service_identity module)
terraform apply

# Add to pre
cd ../pre
terraform apply

# Add to prod
cd ../prod
terraform apply
```

---

## Workflow

### Development Workflow

```
1. Developer needs new service with Azure access
   ↓
2. Platform Engineer adds service to Terraform (services.tf)
   ↓
3. Create PR → Terraform Plan runs automatically
   ↓
4. Review plan → Merge PR
   ↓
5. Terraform Apply runs (creates MI, FIC, SA)
   ↓
6. Developer deploys application via GitOps
   ↓
7. Application uses existing ServiceAccount ✅
```

### Update Workflow (Changing Permissions)

```bash
# Example: Add new Storage Account access to existing service

cd terraform/environments/dev
vi services.tf

# Update module:
module "greeting_service_identity" {
  # ... existing config ...
  
  additional_roles = [
    {
      scope = data.azurerm_storage_account.new_storage.id
      role  = "Storage Blob Data Reader"
    }
  ]
}

terraform plan    # Review changes
terraform apply   # Apply new role assignment
```

### Disaster Recovery Workflow

```bash
# Scenario: Accidentally deleted MI or entire Resource Group

# 1. Checkout infrastructure code
cd terraform/environments/prod

# 2. Terraform will detect missing resources
terraform plan
# Shows: 10 resources to be created (recreation)

# 3. Apply to recreate
terraform apply

# 4. Verify
kubectl get sa -n prod
az identity list -g rg-prod
```

---

## CI/CD Integration

### GitHub Actions Workflows

#### 1. Terraform Plan (on PR)

```yaml
# .github/workflows/terraform-plan.yml
name: Terraform Plan

on:
  pull_request:
    paths:
      - 'terraform/**'

jobs:
  plan:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        environment: [dev, staging, pre, prod]
    
    steps:
      - uses: actions/checkout@v4
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
      
      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: 1.6.0
      
      - name: Terraform Init
        run: |
          cd terraform/environments/${{ matrix.environment }}
          terraform init
      
      - name: Terraform Plan
        run: |
          cd terraform/environments/${{ matrix.environment }}
          terraform plan -out=tfplan
      
      - name: Comment PR
        uses: actions/github-script@v7
        with:
          script: |
            // Post plan output to PR comment
```

#### 2. Terraform Apply (on merge to main)

```yaml
# .github/workflows/terraform-apply-dev.yml
name: Terraform Apply DEV

on:
  push:
    branches:
      - main
    paths:
      - 'terraform/environments/dev/**'

jobs:
  apply:
    runs-on: ubuntu-latest
    environment: dev  # GitHub Environment for approval (optional)
    
    steps:
      - uses: actions/checkout@v4
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
      
      - name: AKS Credentials
        run: |
          az aks get-credentials --resource-group rg-dev --name aks-dev
      
      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3
      
      - name: Terraform Apply
        run: |
          cd terraform/environments/dev
          terraform init
          terraform apply -auto-approve
      
      - name: Export Outputs
        run: |
          cd terraform/environments/dev
          terraform output -json > ../../../outputs/dev-identities.json
      
      - name: Commit Outputs (optional)
        run: |
          git config user.name "Terraform Bot"
          git config user.email "terraform@example.com"
          git add outputs/dev-identities.json
          git commit -m "chore: update dev identity outputs [skip ci]" || true
          git push
```

#### 3. Terraform Apply PROD (manual approval)

```yaml
# .github/workflows/terraform-apply-prod.yml
name: Terraform Apply PROD

on:
  workflow_dispatch:  # Manual trigger only

jobs:
  apply:
    runs-on: ubuntu-latest
    environment: prod  # Requires approval in GitHub Settings
    
    steps:
      # Same as dev but for prod environment
      # Requires manual approval before running
```

### Required GitHub Secrets

```
AZURE_CLIENT_ID          # Service Principal or Managed Identity
AZURE_TENANT_ID
AZURE_SUBSCRIPTION_ID
```

---

## State Access Control and Security

### RBAC Model for State Storage Accounts

**Recommended permission structure:**

```
tfstatedev (in rg-dev):
├── Platform Team: Storage Blob Data Contributor (full access)
├── Dev Team: Storage Blob Data Contributor (full access to dev state)
├── CI/CD Identity: Storage Blob Data Contributor (automation)
└── Read-only users: Storage Blob Data Reader

tfstatestaging (in rg-staging):
├── Platform Team: Storage Blob Data Contributor
├── Dev Team: Storage Blob Data Reader (read-only)
├── CI/CD Identity: Storage Blob Data Contributor
└── QA Team: Storage Blob Data Reader

tfstatepre (in rg-pre):
├── Platform Team: Storage Blob Data Contributor
├── Senior Engineers: Storage Blob Data Reader
└── CI/CD Identity: Storage Blob Data Contributor

tfstateprod (in rg-prod):
├── Platform Team: Storage Blob Data Contributor
├── SRE Team: Storage Blob Data Contributor
├── CI/CD Identity: Storage Blob Data Contributor (with approvals)
└── Auditors: Storage Blob Data Reader
```

### State Backup Strategy

**Automatic backups (built-in Azure features):**

```bash
# Enable point-in-time restore (optional, additional protection)
az storage account blob-service-properties update \
  --account-name tfstateprod \
  --resource-group rg-prod \
  --enable-restore-policy true \
  --restore-days 7

# Enable soft delete (recover deleted blobs)
az storage account blob-service-properties update \
  --account-name tfstateprod \
  --resource-group rg-prod \
  --enable-delete-retention true \
  --delete-retention-days 30
```

**Manual backups (recommended for prod):**

```bash
# Scheduled backup (via GitHub Actions or Azure Automation)
# .github/workflows/state-backup.yml runs daily

az storage blob download \
  --account-name tfstateprod \
  --container-name tfstate \
  --name terraform.tfstate \
  --file "./backups/prod-$(date +%Y%m%d).tfstate" \
  --auth-mode login

# Upload to backup location (different region/subscription)
az storage blob upload \
  --account-name backupstorageaccount \
  --container-name terraform-state-backups \
  --file "./backups/prod-$(date +%Y%m%d).tfstate" \
  --auth-mode login
```

### State Encryption

**All state Storage Accounts should have:**

```bash
# Encryption at rest (enabled by default)
# But verify:
az storage account show \
  --name tfstateprod \
  --resource-group rg-prod \
  --query encryption

# Enable infrastructure encryption (double encryption)
az storage account create \
  --name tfstateprod \
  --resource-group rg-prod \
  --encryption-services blob \
  --require-infrastructure-encryption true
```

---

## Troubleshooting

### Issue: "Backend initialization required"

```bash
# Solution: Run terraform init
cd terraform/environments/dev
terraform init
```

### Issue: "Error acquiring state lock"

```bash
# Another process is running terraform
# Wait for it to finish, or force unlock (dangerous):
terraform force-unlock <LOCK_ID>
```

### Issue: "Managed Identity already exists"

```bash
# Import existing MI into state
terraform import module.greeting_service_identity.azurerm_user_assigned_identity.service \
  /subscriptions/{sub}/resourceGroups/rg-dev/providers/Microsoft.ManagedIdentity/userAssignedIdentities/greeting-service-dev-mi
```

### Issue: "ServiceAccount already exists in K8s"

```bash
# Import existing SA into state
terraform import module.greeting_service_identity.kubernetes_service_account.service \
  dev/greeting-service-sa
```

### Debugging Commands

```bash
# Check Terraform state
terraform state list
terraform state show module.greeting_service_identity.azurerm_user_assigned_identity.service

# Verify in Azure
az identity list -g rg-dev -o table
az identity federated-credential list -g rg-dev --identity-name greeting-service-dev-mi

# Verify in K8s
kubectl get sa -n dev
kubectl describe sa greeting-service-sa -n dev
```

---

## Best Practices

### 1. State Management

- ✅ **DO** use remote backend (Azure Storage per environment)
- ✅ **DO** enable state locking
- ✅ **DO** enable blob versioning on state storage
- ✅ **DO** use separate Storage Accounts per environment
- ✅ **DO** implement RBAC on state Storage Accounts
- ✅ **DO** place state SA in same RG as environment resources
- ❌ **DON'T** commit state files to Git
- ❌ **DON'T** share Storage Accounts between environments
- ❌ **DON'T** manually edit state files
- ❌ **DON'T** use storage account keys (use Azure AD auth)

### 2. Module Design

- ✅ **DO** use reusable modules (workload-identity)
- ✅ **DO** version your modules (Git tags)
- ✅ **DO** document module inputs/outputs
- ❌ **DON'T** hardcode values in modules
- ❌ **DON'T** duplicate code across environments

### 3. Environment Management

- ✅ **DO** test changes in dev first
- ✅ **DO** use `terraform plan` before apply
- ✅ **DO** require approvals for prod changes
- ✅ **DO** use workspace isolation (separate state)
- ❌ **DON'T** apply untested changes to prod
- ❌ **DON'T** share credentials between environments

### 4. Security

- ✅ **DO** use Azure AD authentication for state backend
- ✅ **DO** use Managed Identities for CI/CD
- ✅ **DO** implement least privilege RBAC
- ✅ **DO** rotate Service Principal credentials regularly
- ❌ **DON'T** commit secrets to Git
- ❌ **DON'T** use storage account keys (use Azure AD)
- ❌ **DON'T** grant overly broad permissions

### 5. Documentation

- ✅ **DO** document all custom modules
- ✅ **DO** maintain architecture diagrams
- ✅ **DO** document disaster recovery procedures
- ✅ **DO** keep README up to date
- ❌ **DON'T** assume knowledge is tribal

### 6. Change Management

- ✅ **DO** use Pull Requests for all changes
- ✅ **DO** require code reviews
- ✅ **DO** run automated tests (terraform validate, plan)
- ✅ **DO** use conventional commits
- ❌ **DON'T** push directly to main
- ❌ **DON'T** skip PR reviews for "quick fixes"

### 7. Naming Conventions (Full Isolation)

**Terraform State Storage Accounts:**

| Pattern | Example | Purpose |
|---------|---------|---------|
| `tfstate{env}` | `tfstatedev` | Terraform state for dev environment |
| `tfstate{env}` | `tfstatestaging` | Terraform state for staging |
| `tfstate{env}` | `tfstateprod` | Terraform state for prod |

**Alternative pattern (if existing SA naming differs):**

| Pattern | Example | Purpose |
|---------|---------|---------|
| `{prefix}{env}tfstate` | `hycomcminternaldevstate` | If prefix matches existing SAs |
| `sa{env}tfstate` | `sadevtfstate` | If using 'sa' prefix pattern |

**Choose one naming convention and stick to it consistently across all environments.**

**Key principles:**

- ✅ Clearly distinguish state SA from application SA
- ✅ Include environment in name
- ✅ Use consistent pattern across all environments
- ✅ Keep names under 24 characters (Azure SA limit)
- ✅ Lowercase only (Azure SA requirement)

---

## State Storage Strategy Comparison

### Option 1: Single Shared Storage Account (NOT RECOMMENDED for Full Isolation)

```
Storage Account: tfstateShared (in rg-terraform-state)
└── Container: tfstate
    ├── dev.tfstate
    ├── staging.tfstate
    ├── pre.tfstate
    └── prod.tfstate
```

**Pros:**

- ✅ Simple - only one SA to manage
- ✅ Centralized - all state in one place

**Cons:**

- ❌ **Breaks Full Isolation** - all environments share infrastructure
- ❌ **Security risk** - access to SA = access to all environment states
- ❌ **Single point of failure** - SA corruption affects all environments
- ❌ **RBAC challenges** - hard to give dev team access to dev state only
- ❌ **Compliance issues** - doesn't meet segregation requirements

**Verdict:** ❌ Don't use with Full Isolation Strategy

---

### Option 2: Per-Environment Storage Accounts (RECOMMENDED for Full Isolation)

```
rg-dev
└── tfstatedev
    └── tfstate/terraform.tfstate

rg-staging
└── tfstatestaging
    └── tfstate/terraform.tfstate

rg-pre
└── tfstatepre
    └── tfstate/terraform.tfstate

rg-prod
└── tfstateprod
    └── tfstate/terraform.tfstate
```

**Pros:**

- ✅ **Complete isolation** - aligned with Full Isolation Strategy
- ✅ **Independent RBAC** - granular permissions per environment
- ✅ **Blast radius** - state issues isolated to one environment
- ✅ **Lifecycle independence** - delete dev without touching prod
- ✅ **Compliance** - meets segregation and audit requirements
- ✅ **Clear ownership** - Platform team manages prod state, Dev team manages dev state

**Cons:**

- ⚠️ More Storage Accounts (4 instead of 1)
- ⚠️ Slightly more complex setup (but automatable)

**Verdict:** ✅ **RECOMMENDED for Full Isolation Strategy**

#### RBAC for State Storage Accounts (Per-Environment Permissions)

**Example permissions strategy:**

```bash
# DEV state SA - developers can read/write
az role assignment create \
  --assignee "dev-team@company.com" \
  --role "Storage Blob Data Contributor" \
  --scope "/subscriptions/{sub}/resourceGroups/rg-dev/providers/Microsoft.Storage/storageAccounts/tfstatedev"

# STAGING state SA - developers read-only
az role assignment create \
  --assignee "dev-team@company.com" \
  --role "Storage Blob Data Reader" \
  --scope "/subscriptions/{sub}/resourceGroups/rg-staging/providers/Microsoft.Storage/storageAccounts/tfstatestaging"

# PROD state SA - only Platform/SRE team
az role assignment create \
  --assignee "platform-team@company.com" \
  --role "Storage Blob Data Contributor" \
  --scope "/subscriptions/{sub}/resourceGroups/rg-prod/providers/Microsoft.Storage/storageAccounts/tfstateprod"

# CI/CD Service Principal needs access to all (for automation)
az role assignment create \
  --assignee "<ci-cd-sp-id>" \
  --role "Storage Blob Data Contributor" \
  --scope "/subscriptions/{sub}/resourceGroups/rg-dev/providers/Microsoft.Storage/storageAccounts/tfstatedev"
# Repeat for staging, pre, prod
```

---

### Option 3: State in Git Repository (DON'T DO THIS)

```
infra-workload-identity/
├── terraform/
│   └── environments/
│       └── dev/
│           ├── terraform.tfstate
│           └── terraform.tfstate.backup
```

**Problems:**

- ❌ Contains sensitive data (resource IDs, secrets)
- ❌ Merge conflicts when multiple people work
- ❌ No locking mechanism
- ❌ Large files slow down Git
- ❌ State leaked in Git history

### State in Azure Storage - Per Environment (RECOMMENDED for Full Isolation)

```
DEV (rg-dev)
└── Storage Account: tfstatedev
    └── Container: tfstate
        └── terraform.tfstate

STAGING (rg-staging)
└── Storage Account: tfstatestaging
    └── Container: tfstate
        └── terraform.tfstate

PRE (rg-pre)
└── Storage Account: tfstatepre
    └── Container: tfstate
        └── terraform.tfstate

PROD (rg-prod)
└── Storage Account: tfstateprod
    └── Container: tfstate
        └── terraform.tfstate

infra-workload-identity/ (Git repo)
├── terraform/
│   └── environments/
│       ├── dev/
│       │   ├── backend.tf      # Points to tfstatedev
│       │   └── main.tf
│       ├── staging/
│       │   ├── backend.tf      # Points to tfstatestaging
│       │   └── main.tf
│       └── prod/
│           ├── backend.tf      # Points to tfstateprod
│           └── main.tf
```

**Benefits:**

- ✅ **Complete isolation** - dev state physically separated from prod
- ✅ **Independent RBAC** - Junior devs can access dev state, not prod
- ✅ **State locking** - prevents concurrent access per environment
- ✅ **Encryption at rest** - per environment
- ✅ **Versioning** - independent snapshots per environment
- ✅ **No sensitive data in Git** - all state in Azure
- ✅ **Blast radius minimization** - state corruption affects only one environment
- ✅ **Compliance** - meets data segregation requirements
- ✅ **Scalable** - multiple teams can work on different environments

---

## Frequently Asked Questions (FAQ)

### Q: Why separate Storage Accounts per environment instead of one shared?

**A:** Full Isolation Strategy requires complete separation:

- **Security**: Dev team shouldn't access prod state (contains sensitive resource IDs)
- **Compliance**: Audit requirements often mandate environment segregation
- **Blast radius**: State corruption in dev doesn't affect prod
- **RBAC**: Easier to grant granular permissions per environment
- **Lifecycle**: Can delete dev environment independently

### Q: Where should state Storage Accounts be located?

**A:** Two approaches:

**Option 1: In same RG as environment resources (RECOMMENDED)**

```
rg-dev
├── tfstatedev (state)
├── aks-dev
├── kv-dev
└── sadev (application data)
```
✅ Logical grouping  
✅ Easier to understand  
✅ Can delete entire environment at once  

**Option 2: Separate RG for state**

```
rg-terraform-state-dev
└── tfstatedev

rg-dev
├── aks-dev
├── kv-dev
└── sadev
```
✅ Easier to protect (RBAC on entire RG)  
✅ Easier to backup (separate RG lifecycle)  

**Both are valid - choose based on your organizational policies.**

### Q: What if I accidentally delete state Storage Account?

**A:** This is why backups are critical:

1. **Prevention**: 

   - Enable soft delete (30 days retention)
   - Enable blob versioning
   - Apply resource locks on prod state SA
   - Backup state daily to different location

2. **Recovery**:

   ```bash
   # Restore from backup
   az storage blob restore \
     --account-name tfstateprod \
     --time-to-restore 2024-11-26T10:00:00Z
   
   # Or recreate SA and upload last backup
   az storage account create --name tfstateprod ...
   az storage blob upload --file backup-20241126.tfstate ...
   ```

3. **Last resort** (if no backup):

   ```bash
   # Import existing resources into new state
   terraform import module.service.azurerm_user_assigned_identity.service \
     /subscriptions/{sub}/resourceGroups/{rg}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/{name}
   ```

### Q: How much does per-environment state storage cost?

**A:** Minimal cost:

- **Storage Account**: ~$0.50/month (Standard LRS, low usage)
- **State file size**: Typically < 1 MB (even for 20+ services)
- **Blob operations**: Negligible (few reads/writes per day)

**Total: ~$2/month for 4 environments** - negligible compared to isolation benefits.

### Q: Can I migrate from shared SA to per-environment SA?

**A:** Yes, straightforward process:

```bash
# 1. Create new per-environment Storage Accounts
az storage account create --name tfstatedev --resource-group rg-dev ...

# 2. Copy existing state
az storage blob copy start \
  --source-account-name tfstateshared \
  --source-container tfstate \
  --source-blob dev.tfstate \
  --destination-account-name tfstatedev \
  --destination-container tfstate \
  --destination-blob terraform.tfstate \
  --auth-mode login

# 3. Update backend.tf in code
# 4. Reinitialize Terraform
cd terraform/environments/dev
terraform init -migrate-state

# 5. Verify
terraform state list

# 6. Delete old shared SA (after confirming all envs migrated)
```

### Q: Who needs access to state Storage Accounts?

**A:** Minimal access principle:

**Must have access:**

- CI/CD Service Principal (automation)
- Platform Engineering team (managing infrastructure)
- Terraform execution context (local or remote)

**May have read-only access:**

- Senior engineers (troubleshooting)
- Auditors (compliance review)
- Monitoring systems (state drift detection)

**Should NOT have access:**

- Application developers (they work with GitOps, not Terraform)
- QA team (they test applications, not infrastructure)
- Anyone without infrastructure responsibilities

### Q: Should state SA be in the same subscription as resources?

**A:** Depends on your organizational structure:

**Same subscription (typical):**

```
Subscription: Production
├── rg-dev → tfstatedev
├── rg-staging → tfstatestaging
└── rg-prod → tfstateprod
```
✅ Simpler  
✅ Single billing  
✅ Unified RBAC  

**Separate subscription (high-security orgs):**

```
Subscription: Infrastructure
├── rg-tfstate-dev → tfstatedev
├── rg-tfstate-staging → tfstatestaging
└── rg-tfstate-prod → tfstateprod

Subscription: Production
├── rg-dev → aks-dev, kv-dev
├── rg-staging → aks-staging, kv-staging
└── rg-prod → aks-prod, kv-prod
```

✅ Maximum isolation  
✅ Can restrict subscription access  
✅ Centralized state management  
⚠️ More complex RBAC setup  

---

## Support and Contributing

### Getting Help

- **Documentation:** Check `/docs` folder for detailed guides
- **Issues:** Open GitHub issue with `[help]` tag
- **Slack:** #platform-engineering channel

### Contributing

1. Fork the repository
2. Create feature branch: `git checkout -b feature/my-change`
3. Make changes
4. Run validation: `./scripts/validate-all.sh`
5. Commit: `git commit -m "feat: description"`
6. Push: `git push origin feature/my-change`
7. Create Pull Request

### Code Review Checklist

- [ ] Terraform validate passes
- [ ] Terraform plan reviewed
- [ ] Documentation updated
- [ ] No secrets in code
- [ ] Tested in dev environment

---

## Additional Resources

- [Terraform Azure Provider Docs](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
- [Azure Workload Identity](https://learn.microsoft.com/azure/aks/workload-identity-overview)
- [Terraform Backend Configuration](https://developer.hashicorp.com/terraform/language/settings/backends/azurerm)
- [Full Isolation Strategy](../FULL-ISOLATION-STRATEGY.md)

---

**Version:** 1.0.0  
**Last Updated:** 2025-11-27


