# GitHub Actions Integration with Azure (ACR + AKS)

Complete guide for integrating GitHub Actions with Azure Container Registry (ACR) and Azure Kubernetes Service (AKS) using OpenID Connect (OIDC) federated identity credentials.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Prerequisites](#prerequisites)
- [Part 1: GitHub Actions to ACR Integration](#part-1-github-actions-to-acr-integration)
- [Part 2: GitHub Actions to AKS Integration](#part-2-github-actions-to-aks-integration)
- [Approach A: Single App Registration](#approach-a-single-app-registration-for-all-environments)
- [Approach B: Per-Environment App Registration](#approach-b-per-environment-app-registration)
- [Comparison](#comparison-of-approaches)
- [Testing](#testing-the-integration)
- [Troubleshooting](#troubleshooting)

---

## Architecture Overview

### Repository Structure

```
example-organization/
├── github-actions-templates/          # Reusable workflows
│   └── .github/workflows/
│       └── build.yml                  # CI: Build & Push to ACR
│
├── gitops/                            # GitOps deployment repo
│   └── .github/workflows/
│       └── deploy.yml                 # CD: Deploy to AKS
│
├── greeting-service/                  # Service repo
│   └── .github/workflows/
│       └── cicd.yml                   # Calls build.yml + triggers gitops
│
└── hello-service/                     # Service repo
    └── .github/workflows/
        └── cicd.yml                   # Calls build.yml + triggers gitops
```

### Azure Resources per Environment

```
Azure Subscription
├── ecare-dev-rg                       # Resource Group
│   ├── ecare-dev-acr                  # Container Registry
│   └── ecare-dev-aks                  # Kubernetes Cluster
│
├── ecare-staging-rg
│   ├── ecare-staging-acr
│   └── ecare-staging-aks
│
├── ecare-pre-rg
│   ├── ecare-pre-acr
│   └── ecare-pre-aks
│
└── ecare-prod-rg
    ├── ecare-prod-acr
    └── ecare-prod-aks
```

### Workflow Flow

```
1. Service CI (greeting-service)
   └─ Calls build.yml (github-actions-templates)
      └─ Authenticates to Azure (OIDC)
      └─ Pushes image to ACR (dev)
      └─ Returns image_tag
   └─ Triggers deploy.yml (gitops) via repository_dispatch

2. GitOps CD (gitops)
   └─ deploy.yml receives trigger
      └─ Authenticates to Azure (OIDC)
      └─ Gets AKS credentials
      └─ Deploys via Helm to AKS
```

---

## Prerequisites

### Azure Resources

- Azure Subscription with permissions to create:
  - App Registrations
  - Service Principals
  - Role Assignments
- 4 Resource Groups (dev, staging, pre, prod)
- 4 Azure Container Registries (one per environment)
- 4 Azure Kubernetes Service clusters (one per environment)

### Tools

- Azure CLI (`az`) version 2.30.0 or higher
- `kubectl` version compatible with your AKS
- `jq` for JSON processing (optional)

### Permissions

- Owner or User Access Administrator role on the subscription
- Application Administrator role in Azure AD

---

## Part 1: GitHub Actions to ACR Integration

### Overview

GitHub Actions needs to:

1. Authenticate to Azure using OIDC (no secrets!)
2. Log in to Azure Container Registry
3. Push Docker images

### Step 1.1: Create App Registration (Azure AD)

For both approaches:

- A Single App Registration 
- B Per-environment App Registrations

start by creating App Registration(s).

#### Command

```bash
# Set variables
SUBSCRIPTION_ID="<your-subscription-id>"
TENANT_ID="<your-tenant-id>"

# Approach A: Single App Registration
az ad app create --display-name "GitHubActions-ACR-AKS-All"

# Get App ID
APP_ID=$(az ad app list --display-name "GitHubActions-ACR-AKS-All" --query [0].appId -o tsv)
echo "App ID (Client ID): $APP_ID"

# Approach B: Per-environment App Registrations
az ad app create --display-name "GitHubActions-ACR-AKS-Dev"
az ad app create --display-name "GitHubActions-ACR-AKS-Staging"
az ad app create --display-name "GitHubActions-ACR-AKS-Pre"
az ad app create --display-name "GitHubActions-ACR-AKS-Prod"

# Get App IDs
DEV_APP_ID=$(az ad app list --display-name "GitHubActions-ACR-AKS-Dev" --query [0].appId -o tsv)
STAGING_APP_ID=$(az ad app list --display-name "GitHubActions-ACR-AKS-Staging" --query [0].appId -o tsv)
PRE_APP_ID=$(az ad app list --display-name "GitHubActions-ACR-AKS-Pre" --query [0].appId -o tsv)
PROD_APP_ID=$(az ad app list --display-name "GitHubActions-ACR-AKS-Prod" --query [0].appId -o tsv)
```

### Step 1.2: Create Service Principal

```bash
# Approach A: Single Service Principal
az ad sp create --id $APP_ID

# Get Object ID
SP_OBJECT_ID=$(az ad sp show --id $APP_ID --query id -o tsv)
echo "Service Principal Object ID: $SP_OBJECT_ID"

# Approach B: Per-environment Service Principals
az ad sp create --id $DEV_APP_ID
az ad sp create --id $STAGING_APP_ID
az ad sp create --id $PRE_APP_ID
az ad sp create --id $PROD_APP_ID

# Get Object IDs
DEV_SP_OBJECT_ID=$(az ad sp show --id $DEV_APP_ID --query id -o tsv)
STAGING_SP_OBJECT_ID=$(az ad sp show --id $STAGING_APP_ID --query id -o tsv)
PRE_SP_OBJECT_ID=$(az ad sp show --id $PRE_APP_ID --query id -o tsv)
PROD_SP_OBJECT_ID=$(az ad sp show --id $PROD_APP_ID --query id -o tsv)
```

### Step 1.3: Assign RBAC Role to ACR

Service Principal needs `AcrPush` role to push images to ACR.

#### Approach A: Single SP with access to all ACRs

```bash
SUBSCRIPTION_ID="<your-subscription-id>"

# Dev ACR
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-dev-rg/providers/Microsoft.ContainerRegistry/registries/ecare-dev-acr"

# Staging ACR
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-staging-rg/providers/Microsoft.ContainerRegistry/registries/ecare-staging-acr"

# Pre ACR
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-pre-rg/providers/Microsoft.ContainerRegistry/registries/ecare-pre-acr"

# Prod ACR
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-prod-rg/providers/Microsoft.ContainerRegistry/registries/ecare-prod-acr"
```

#### Approach B: Per-environment SP (isolated access)

```bash
# Dev SP -> Dev ACR only
az role assignment create \
  --assignee $DEV_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-dev-rg/providers/Microsoft.ContainerRegistry/registries/ecare-dev-acr"

# Staging SP -> Staging ACR only
az role assignment create \
  --assignee $STAGING_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-staging-rg/providers/Microsoft.ContainerRegistry/registries/ecare-staging-acr"

# Pre SP -> Pre ACR only
az role assignment create \
  --assignee $PRE_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-pre-rg/providers/Microsoft.ContainerRegistry/registries/ecare-pre-acr"

# Prod SP -> Prod ACR only
az role assignment create \
  --assignee $PROD_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-prod-rg/providers/Microsoft.ContainerRegistry/registries/ecare-prod-acr"
```

### Step 1.4: Configure OIDC Federated Credentials for GitHub Actions

This allows GitHub Actions to authenticate without storing secrets.

#### For Service Repos (greeting-service, hello-service)

These workflows run in service repos and push to ACR.

**Approach A: Single App Registration**

```bash
# Federated credential for greeting-service main branch
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGreetingServiceMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/greeting-service:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Federated credential for greeting-service pull requests
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGreetingServicePR",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/greeting-service:pull_request",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Repeat for hello-service
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubHelloServiceMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/hello-service:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubHelloServicePR",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/hello-service:pull_request",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

**Approach B: Per-environment App Registration**

For Approach B, service repos only push to dev ACR, so only dev App Registration needs service repo credentials.

```bash
# Dev App Registration - for service repos
az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubGreetingServiceMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/greeting-service:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubGreetingServicePR",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/greeting-service:pull_request",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubHelloServiceMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/hello-service:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubHelloServicePR",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/hello-service:pull_request",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

### Step 1.5: Configure GitHub Secrets and Variables

#### For Service Repos (greeting-service, hello-service)

Navigate to: `Settings -> Secrets and variables -> Actions`

**Repository secrets:**

```
AZURE_CLIENT_ID          = <APP_ID or DEV_APP_ID for Approach B>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
GITOPS_PAT               = <GitHub Personal Access Token for repository_dispatch>
```

**Repository variables:**

```
ACR_NAME                 = ecare-dev-acr
ACR_LOGIN_SERVER         = ecare-dev-acr.azurecr.io
```

Note: For Approach A, all service repos use the same APP_ID. For Approach B, service repos use DEV_APP_ID since they only push to dev ACR.

### Step 1.6: Use in GitHub Actions Workflow

#### In build.yml (github-actions-templates)

```yaml
name: Build Java Service (CI only)

on:
  workflow_call:
    inputs:
      app_name:
        type: string
        required: true
    outputs:
      image_tag:
        value: ${{ jobs.build.outputs.image_tag }}
    secrets:
      AZURE_CLIENT_ID:
        required: true
      AZURE_TENANT_ID:
        required: true
      AZURE_SUBSCRIPTION_ID:
        required: true

permissions:
  id-token: write        # Required for OIDC
  contents: read

env:
  APP_NAME: ${{ inputs.app_name }}
  ACR_NAME: ${{ vars.ACR_NAME }}              # From calling repo variables
  ACR_LOGIN_SERVER: ${{ vars.ACR_LOGIN_SERVER }}

jobs:
  build:
    runs-on: ubuntu-latest
    outputs:
      image_tag: ${{ steps.set_sha.outputs.short_sha }}

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Set up JDK 21
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: "21"

      - name: Build Maven
        run: mvn -B verify

      - name: Set SHORT_SHA
        id: set_sha
        run: echo "short_sha=${GITHUB_SHA::7}" >> $GITHUB_OUTPUT

      - name: Build Docker image
        if: github.event_name == 'push'
        run: docker build -t ${APP_NAME}:${GITHUB_SHA::7} .

      # OIDC Authentication
      - name: Azure Login (OIDC)
        if: github.event_name == 'push'
        uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      # ACR Login
      - name: Login to ACR
        if: github.event_name == 'push'
        run: az acr login --name ${ACR_NAME}

      # Tag and Push
      - name: Tag and push image
        if: github.event_name == 'push'
        run: |
          docker tag ${APP_NAME}:${GITHUB_SHA::7} ${ACR_LOGIN_SERVER}/${APP_NAME}:${GITHUB_SHA::7}
          docker push ${ACR_LOGIN_SERVER}/${APP_NAME}:${GITHUB_SHA::7}
```

---

## Part 2: GitHub Actions to AKS Integration

### Overview

GitHub Actions (gitops repo) needs to:
1. Authenticate to Azure using OIDC
2. Get AKS credentials (`az aks get-credentials`)
3. Deploy to AKS via Helm/kubectl (requires Kubernetes RBAC)

### Step 2.1: Assign RBAC Role to AKS

Service Principal needs `Azure Kubernetes Service Cluster User Role` to get credentials.

#### Approach A: Single SP with access to all AKS clusters

```bash
SUBSCRIPTION_ID="<your-subscription-id>"

# Dev AKS
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-dev-rg/providers/Microsoft.ContainerService/managedClusters/ecare-dev-aks"

# Staging AKS
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-staging-rg/providers/Microsoft.ContainerService/managedClusters/ecare-staging-aks"

# Pre AKS
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-pre-rg/providers/Microsoft.ContainerService/managedClusters/ecare-pre-aks"

# Prod AKS
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-prod-rg/providers/Microsoft.ContainerService/managedClusters/ecare-prod-aks"
```

#### Approach B: Per-environment SP (isolated access)

```bash
# Dev SP -> Dev AKS only
az role assignment create \
  --assignee $DEV_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-dev-rg/providers/Microsoft.ContainerService/managedClusters/ecare-dev-aks"

# Staging SP -> Staging AKS only
az role assignment create \
  --assignee $STAGING_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-staging-rg/providers/Microsoft.ContainerService/managedClusters/ecare-staging-aks"

# Pre SP -> Pre AKS only
az role assignment create \
  --assignee $PRE_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-pre-rg/providers/Microsoft.ContainerService/managedClusters/ecare-pre-aks"

# Prod SP -> Prod AKS only
az role assignment create \
  --assignee $PROD_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-prod-rg/providers/Microsoft.ContainerService/managedClusters/ecare-prod-aks"
```

### Step 2.2: Configure Kubernetes RBAC

After getting AKS credentials, GitHub Actions needs permissions to deploy. This is done via Kubernetes RBAC.

#### Option 1: ClusterRoleBinding (cluster-wide access)

This gives the Service Principal admin access to the entire cluster.

```bash
# Get AKS credentials (locally, for configuration)
az aks get-credentials --resource-group ecare-dev-rg --name ecare-dev-aks --overwrite-existing

# Get Service Principal Object ID
SP_OBJECT_ID="<your-sp-object-id>"

# Create ClusterRoleBinding
kubectl create clusterrolebinding github-actions-admin \
  --clusterrole=cluster-admin \
  --user="${SP_OBJECT_ID}"

# Repeat for each environment (staging, pre, prod)
az aks get-credentials --resource-group ecare-staging-rg --name ecare-staging-aks --overwrite-existing
kubectl create clusterrolebinding github-actions-admin \
  --clusterrole=cluster-admin \
  --user="${STAGING_SP_OBJECT_ID}"  # For Approach B

# And so on for pre and prod...
```

#### Option 2: RoleBinding per namespace (recommended)

More secure - limits access to specific namespaces (dev, staging, pre, prod).

```yaml
# Apply this in each environment's AKS cluster
# Save as github-actions-rbac.yaml

---
apiVersion: v1
kind: Namespace
metadata:
  name: dev
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: deployment-manager
  namespace: dev
rules:
  - apiGroups: ["apps", ""]
    resources: ["deployments", "services", "pods", "configmaps", "secrets"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: [""]
    resources: ["namespaces"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: github-actions-deployment
  namespace: dev
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: deployment-manager
subjects:
  - kind: User
    name: "<SP_OBJECT_ID>"          # Service Principal Object ID
    apiGroup: rbac.authorization.k8s.io
```

Apply:

```bash
# For dev environment
az aks get-credentials --resource-group ecare-dev-rg --name ecare-dev-aks --overwrite-existing

# Update github-actions-rbac.yaml with SP_OBJECT_ID
kubectl apply -f github-actions-rbac.yaml

# Repeat for staging, pre, prod (change namespace name in YAML)
```

**For Approach B**, use different `SP_OBJECT_ID` for each environment:

- dev namespace: `DEV_SP_OBJECT_ID`
- staging namespace: `STAGING_SP_OBJECT_ID`
- pre namespace: `PRE_SP_OBJECT_ID`
- prod namespace: `PROD_SP_OBJECT_ID`

### Step 2.3: Configure OIDC Federated Credentials for GitOps Repo

#### Approach A: Single App Registration

```bash
# Main branch
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Dev environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsDev",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:dev",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Staging environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsStaging",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:staging",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Pre environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsPre",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:pre",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Prod environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsProd",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:prod",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

#### Approach B: Per-environment App Registrations

```bash
# Dev App Registration
az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubGitOpsDevMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubGitOpsDevEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:dev",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Staging App Registration
az ad app federated-credential create --id $STAGING_APP_ID --parameters '{
  "name": "GitHubGitOpsStagingMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $STAGING_APP_ID --parameters '{
  "name": "GitHubGitOpsStagingEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:staging",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Pre App Registration
az ad app federated-credential create --id $PRE_APP_ID --parameters '{
  "name": "GitHubGitOpsPreMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $PRE_APP_ID --parameters '{
  "name": "GitHubGitOpsPreEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:pre",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Prod App Registration
az ad app federated-credential create --id $PROD_APP_ID --parameters '{
  "name": "GitHubGitOpsProdMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $PROD_APP_ID --parameters '{
  "name": "GitHubGitOpsProdEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:example-organization/gitops:environment:prod",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

### Step 2.4: Configure GitHub Environments in gitops repo

Navigate to: `gitops -> Settings -> Environments`

Create 4 environments: `dev`, `staging`, `pre`, `prod`

#### Approach A: Single App Registration

All environments use the same CLIENT_ID.

**Environment: dev**

Secrets:

```
AZURE_CLIENT_ID          = <APP_ID>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

Variables:

```
ACR_NAME                 = ecare-dev-acr
ACR_LOGIN_SERVER         = ecare-dev-acr.azurecr.io
AKS_NAME                 = ecare-dev-aks
AKS_RG                   = ecare-dev-rg
```

**Environment: staging**

Secrets: (same values as dev)

```
AZURE_CLIENT_ID          = <APP_ID>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

Variables:

```
ACR_NAME                 = ecare-staging-acr
ACR_LOGIN_SERVER         = ecare-staging-acr.azurecr.io
AKS_NAME                 = ecare-staging-aks
AKS_RG                   = ecare-staging-rg
```

**Environment: pre**

Secrets: (same values)
Variables: (ecare-pre-*)

**Environment: prod**

Secrets: (same values)
Variables: (ecare-prod-*)

Protection rules: Required reviewers (ops team)

#### Approach B: Per-environment App Registrations

Each environment uses a different CLIENT_ID.

**Environment: dev**

Secrets:

```
AZURE_CLIENT_ID          = <DEV_APP_ID>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

Variables:

```
ACR_NAME                 = ecare-dev-acr
ACR_LOGIN_SERVER         = ecare-dev-acr.azurecr.io
AKS_NAME                 = ecare-dev-aks
AKS_RG                   = ecare-dev-rg
```

**Environment: staging**

Secrets:

```
AZURE_CLIENT_ID          = <STAGING_APP_ID>    # Different!
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

Variables:

```
ACR_NAME                 = ecare-staging-acr
ACR_LOGIN_SERVER         = ecare-staging-acr.azurecr.io
AKS_NAME                 = ecare-staging-aks
AKS_RG                   = ecare-staging-rg
```

**Environment: pre**

Secrets: `AZURE_CLIENT_ID = <PRE_APP_ID>`

Variables: (ecare-pre-*)

**Environment: prod**

Secrets: `AZURE_CLIENT_ID = <PROD_APP_ID>`

Variables: (ecare-prod-*)

Protection rules: Required reviewers (ops team)

### Step 2.5: Use in GitHub Actions Workflow (deploy.yml)

```yaml
name: Deploy to AKS

on:
  repository_dispatch:
    types: [deploy]
  workflow_dispatch:
    inputs:
      app_name:
        description: 'Application name'
        required: true
      environment:
        description: 'Target environment'
        required: true
        type: choice
        options:
          - dev
          - staging
          - pre
          - prod
      image_tag:
        description: 'Image tag'
        required: true

permissions:
  id-token: write        # Required for OIDC
  contents: write        # For committing values files

jobs:
  deploy-to-aks:
    name: "Deploy to ${{ github.event.inputs.environment || github.event.client_payload.environment }}"
    runs-on: ubuntu-latest
    
    # Use GitHub Environment (secrets/variables are per-environment)
    environment: ${{ github.event.inputs.environment || github.event.client_payload.environment }}
    
    steps:
      - name: Checkout gitops repo
        uses: actions/checkout@v4
        with:
          token: ${{ secrets.GITHUB_TOKEN }}

      - name: Parse inputs
        id: parse
        run: |
          if [ "${{ github.event_name }}" == "repository_dispatch" ]; then
            echo "app_name=${{ github.event.client_payload.app_name }}" >> $GITHUB_OUTPUT
            echo "environment=${{ github.event.client_payload.environment }}" >> $GITHUB_OUTPUT
            echo "image_tag=${{ github.event.client_payload.image_tag }}" >> $GITHUB_OUTPUT
            echo "acr_server=${{ github.event.client_payload.acr_server }}" >> $GITHUB_OUTPUT
          else
            echo "app_name=${{ github.event.inputs.app_name }}" >> $GITHUB_OUTPUT
            echo "environment=${{ github.event.inputs.environment }}" >> $GITHUB_OUTPUT
            echo "image_tag=${{ github.event.inputs.image_tag }}" >> $GITHUB_OUTPUT
            echo "acr_server=${{ vars.ACR_LOGIN_SERVER }}" >> $GITHUB_OUTPUT
          fi

      - name: Validate app exists
        run: |
          if [ ! -d "apps/${{ steps.parse.outputs.app_name }}" ]; then
            echo "Error: App does not exist"
            exit 1
          fi

      - name: Install yq
        run: |
          sudo wget -qO /usr/local/bin/yq https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64
          sudo chmod +x /usr/local/bin/yq

      - name: Update values file
        run: |
          VALUES_FILE="apps/${{ steps.parse.outputs.app_name }}/values-${{ steps.parse.outputs.environment }}.yaml"
          
          yq eval -i ".java-service.image.repository = \"${{ steps.parse.outputs.acr_server }}/${{ steps.parse.outputs.app_name }}\"" "$VALUES_FILE"
          yq eval -i ".java-service.image.tag = \"${{ steps.parse.outputs.image_tag }}\"" "$VALUES_FILE"

      - name: Commit changes
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "github-actions[bot]@users.noreply.github.com"
          git add apps/${{ steps.parse.outputs.app_name }}/values-${{ steps.parse.outputs.environment }}.yaml
          git commit -m "deploy: ${{ steps.parse.outputs.app_name }} to ${{ steps.parse.outputs.environment }} - ${{ steps.parse.outputs.image_tag }}"
          git push

      # OIDC Authentication
      - name: Azure Login (OIDC)
        uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}         # From environment
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      # ACR Login (needed to pull images in AKS)
      - name: Azure Container Registry Login
        run: az acr login --name ${{ vars.ACR_NAME }}       # From environment

      # Get AKS credentials
      - name: Set up kubectl for AKS
        run: |
          az aks get-credentials \
            --resource-group ${{ vars.AKS_RG }} \
            --name ${{ vars.AKS_NAME }} \
            --overwrite-existing

      # Verify kubectl access
      - name: Verify AKS access
        run: |
          kubectl get nodes
          kubectl get namespaces

      # Helm deploy
      - name: Deploy to AKS via Helm
        run: |
          cd apps/${{ steps.parse.outputs.app_name }}
          
          helm repo add example-organization https://example-organization.github.io/helm/charts
          helm repo update
          helm dependency update
          
          # Preview manifests (for debugging)
          echo "Preview of Kubernetes manifests"
          echo "=========================================="
          helm template ${{ steps.parse.outputs.app_name }} . \
            --namespace ${{ steps.parse.outputs.environment }} \
            -f values-${{ steps.parse.outputs.environment }}.yaml
          echo "=========================================="
          
          # Deploy
          helm upgrade --install ${{ steps.parse.outputs.app_name }} . \
            --namespace ${{ steps.parse.outputs.environment }} \
            --create-namespace \
            -f values-${{ steps.parse.outputs.environment }}.yaml \
            --wait --timeout 5m
          
          echo "Deployment complete"

      - name: Deployment Summary
        run: |
          echo "### Deployment Summary" >> $GITHUB_STEP_SUMMARY
          echo "- **App**: ${{ steps.parse.outputs.app_name }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Environment**: ${{ steps.parse.outputs.environment }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Image Tag**: ${{ steps.parse.outputs.image_tag }}" >> $GITHUB_STEP_SUMMARY
          echo "- **ACR**: ${{ vars.ACR_LOGIN_SERVER }}" >> $GITHUB_STEP_SUMMARY
          echo "- **AKS**: ${{ vars.AKS_NAME }} (RG: ${{ vars.AKS_RG }})" >> $GITHUB_STEP_SUMMARY
          echo "- **Namespace**: ${{ steps.parse.outputs.environment }}" >> $GITHUB_STEP_SUMMARY
```

---

## Approach A: Single App Registration for All Environments

### Summary

- **1 App Registration** (`GitHubActions-ACR-AKS-All`)
- **1 Service Principal**
- **RBAC**: SP has access to all 4 ACRs and all 4 AKS clusters
- **Federated Credentials**: 
  - Service repos: 2 per repo (main + PR) = 4 total (greeting-service, hello-service)
  - GitOps repo: 5 total (main + 4 environments)
  - **Total: 9 federated credentials**
- **GitHub Secrets**: Same CLIENT_ID across all environments in gitops repo
- **GitHub Variables**: Different per environment (ACR_NAME, AKS_NAME, etc.)

### Pros

- Simpler configuration (1 SP to manage)
- Fewer federated credentials (9 vs 16)
- Easier maintenance
- Sufficient for most use cases

### Cons

- Less isolation (SP has access to all environments)
- Security risk: compromise of SP affects all environments
- May not meet strict compliance requirements

### When to Use

- Small to medium teams (up to 50 developers)
- Lower compliance requirements
- Faster iteration needed
- Simpler operational overhead preferred

---

## Approach B: Per-Environment App Registration

### Summary

- **4 App Registrations** (one per environment)
- **4 Service Principals**
- **RBAC**: Each SP has access only to its environment's ACR and AKS
- **Federated Credentials**:
  - Dev SP: Service repos (4 total) + gitops dev (2 total) = 6
  - Staging SP: gitops staging (2 total) = 2
  - Pre SP: gitops pre (2 total) = 2
  - Prod SP: gitops prod (2 total) = 2
  - **Total: 12 federated credentials**
- **GitHub Secrets**: Different CLIENT_ID per environment in gitops repo
- **GitHub Variables**: Different per environment (ACR_NAME, AKS_NAME, etc.)

### Pros

- Full isolation (dev SP cannot access prod)
- Better security (breach in dev doesn't affect prod)
- Compliance-friendly (least privilege principle)
- Clear audit trails per environment

### Cons

- More complex configuration (4 SPs to manage)
- More federated credentials (12 vs 9)
- More maintenance overhead
- Credential rotation more time-consuming

### When to Use

- Large teams (50+ developers)
- High compliance requirements (SOC2, ISO 27001, HIPAA, etc.)
- Strict environment separation needed
- Enterprise organizations

---

## Comparison of Approaches

| Aspect | Approach A (Single) | Approach B (Per-Environment) |
|--------|---------------------|------------------------------|
| **App Registrations** | 1 | 4 |
| **Service Principals** | 1 | 4 |
| **Federated Credentials** | 9 | 12 |
| **RBAC Complexity** | Low | Medium |
| **Environment Isolation** | Low | High |
| **Security** | Good | Excellent |
| **Maintenance** | Easy | Moderate |
| **Compliance** | Suitable for most | Enterprise-grade |
| **Setup Time** | 30 minutes | 60 minutes |
| **Recommended for** | Small/medium teams | Large teams, strict compliance |

---

## Testing the Integration

### Test ACR Integration (Service Repo)

1. Push a change to `greeting-service` main branch
2. Check GitHub Actions workflow execution
3. Verify Azure OIDC login step succeeds
4. Verify ACR login step succeeds
5. Verify image push to ACR succeeds
6. Check ACR for the new image:

```bash
az acr repository show-tags \
  --name ecare-dev-acr \
  --repository greeting-service \
  --output table
```

### Test AKS Integration (GitOps Repo)

1. Trigger `deploy.yml` workflow (manually or via repository_dispatch)
2. Check GitHub Actions workflow execution
3. Verify Azure OIDC login step succeeds
4. Verify `az aks get-credentials` succeeds
5. Verify `kubectl get nodes` succeeds (Kubernetes RBAC working)
6. Verify Helm deploy succeeds
7. Check deployment in AKS:

```bash
az aks get-credentials --resource-group ecare-dev-rg --name ecare-dev-aks
kubectl get pods -n dev
kubectl get deployments -n dev
kubectl logs -n dev deployment/greeting-service
```

### End-to-End Test

1. Make a code change in `greeting-service`
2. Push to main branch
3. CI workflow in `greeting-service` runs (build.yml)
4. Image pushed to ACR
5. `deploy-to-dev` job triggers `gitops/deploy.yml`
6. CD workflow in `gitops` runs
7. Application deployed to AKS dev namespace
8. Verify application is running:

```bash
kubectl get pods -n dev
kubectl logs -n dev deployment/greeting-service --tail=50
```

---

## Troubleshooting

### OIDC Login Fails

**Error**: `AADSTS700213: No matching federated identity record found`

**Cause**: Federated credential not configured or subject mismatch

**Solution**:

1. Check federated credentials:
```bash
az ad app federated-credential list --id $APP_ID --output table
```

2. Verify subject matches:
   - For main branch: `repo:example-organization/<repo-name>:ref:refs/heads/main`
   - For PR: `repo:example-organization/<repo-name>:pull_request`
   - For environment: `repo:example-organization/<repo-name>:environment:<env-name>`

3. Check in GitHub Actions logs: Look for "Federated token details" section

4. Recreate federated credential if needed:
```bash
az ad app federated-credential delete --id $APP_ID --federated-credential-id <credential-name>
az ad app federated-credential create --id $APP_ID --parameters '{...}'
```

### ACR Login Fails

**Error**: `unauthorized: authentication required`

**Cause**: Service Principal doesn't have AcrPush role

**Solution**:

```bash
# Check role assignments
az role assignment list --assignee $SP_OBJECT_ID --output table

# Add AcrPush role
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-dev-rg/providers/Microsoft.ContainerRegistry/registries/ecare-dev-acr"
```

### AKS get-credentials Fails

**Error**: `The client does not have authorization to perform action`

**Cause**: Service Principal doesn't have AKS Cluster User role

**Solution**:

```bash
# Add role
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ecare-dev-rg/providers/Microsoft.ContainerService/managedClusters/ecare-dev-aks"
```

### Helm Deploy Fails (Forbidden)

**Error**: `Error: UPGRADE FAILED: cannot get resource "deployments" in API group "apps"`

**Cause**: Kubernetes RBAC not configured

**Solution**:

1. Check if RoleBinding exists:
```bash
kubectl get rolebinding -n dev github-actions-deployment
```

2. Verify Service Principal Object ID in RoleBinding:
```bash
kubectl get rolebinding -n dev github-actions-deployment -o yaml
```

3. Recreate RoleBinding with correct SP Object ID:
```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: github-actions-deployment
  namespace: dev
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: deployment-manager
subjects:
  - kind: User
    name: "<SP_OBJECT_ID>"
    apiGroup: rbac.authorization.k8s.io
```

Apply:
```bash
kubectl apply -f rolebinding.yaml
```

### Variables Not Found

**Error**: Variables like `ACR_NAME` are empty

**Cause**: Variables not defined in the correct location

**Solution**:

- For `build.yml` (reusable workflow): Define variables in **calling repo** (greeting-service), not in github-actions-templates
- For `deploy.yml`: Define variables in **GitHub Environment** (dev, staging, pre, prod), not in repository-level variables

Navigate to:

- Service repo: `Settings -> Secrets and variables -> Actions -> Repository variables`
- GitOps repo: `Settings -> Environments -> [env-name] -> Environment variables`

---

## Security Best Practices

1. **Use OIDC** (no long-lived secrets stored in GitHub)
2. **Principle of Least Privilege**: Use Approach B for better isolation
3. **Environment Protection Rules**: Require reviews for prod deployments
4. **Kubernetes RBAC**: Use RoleBinding per namespace, not ClusterRoleBinding
5. **Rotate Credentials**: Even with OIDC, rotate Service Principals periodically
6. **Audit Logs**: Enable Azure Activity Log and AKS audit logs
7. **Network Security**: Use Azure Private Link for ACR and AKS
8. **Image Scanning**: Integrate vulnerability scanning in CI pipeline

---

## Next Steps

1. Complete Azure setup (App Registrations, RBAC)
2. Configure GitHub secrets and variables
3. Test ACR integration (CI pipeline)
4. Configure Kubernetes RBAC in AKS
5. Test AKS integration (CD pipeline)
6. Run end-to-end test
7. Document for team
8. Roll out to remaining services

---

## References

- [GitHub Actions OIDC with Azure](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-in-azure)
- [Azure Workload Identity Federation](https://learn.microsoft.com/en-us/azure/active-directory/develop/workload-identity-federation)
- [Azure Container Registry Authentication](https://learn.microsoft.com/en-us/azure/container-registry/container-registry-authentication)
- [AKS RBAC](https://learn.microsoft.com/en-us/azure/aks/concepts-identity)
- [GitHub Environments](https://docs.github.com/en/actions/deployment/targeting-different-environments/using-environments-for-deployment)

---

**Version**: 1.0  
**Last Updated**: 2025-11-26

