# Konfiguracja GitOps dla oddzielnych zasobów per środowisko

**Scenariusz**: Każde środowisko (dev, staging, pre, prod) ma własne:

- Resource Group: `ebok-<env>-rg`
- Azure Container Registry: `ebok-<env>-acr`
- Azure Kubernetes Service: `ebok-<env>-aks`

---

## 🎯 Warianty konfiguracji

### Wariant A: Jeden Service Principal dla wszystkich środowisk

**Koncepcja**: Jeden SP z odpowiednimi uprawnieniami RBAC do wszystkich zasobów.

#### Azure Setup

**1. Utwórz App Registration**

```bash
az ad app create --display-name "GitHubActions-GitOps-All-Envs"
APP_ID=$(az ad app list --display-name "GitHubActions-GitOps-All-Envs" --query [0].appId -o tsv)
```

**2. Utwórz Service Principal**

```bash
az ad sp create --id $APP_ID
SP_OBJECT_ID=$(az ad sp list --display-name "GitHubActions-GitOps-All-Envs" --query [0].id -o tsv)
```

**3. Nadaj uprawnienia RBAC do wszystkich zasobów**

```bash
SUBSCRIPTION_ID="<your-subscription-id>"

# Dev
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-dev-rg/providers/Microsoft.ContainerRegistry/registries/ebok-dev-acr"

az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-dev-rg/providers/Microsoft.ContainerService/managedClusters/ebok-dev-aks"

# Staging
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-staging-rg/providers/Microsoft.ContainerRegistry/registries/ebok-staging-acr"

az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-staging-rg/providers/Microsoft.ContainerService/managedClusters/ebok-staging-aks"

# Pre
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-pre-rg/providers/Microsoft.ContainerRegistry/registries/ebok-pre-acr"

az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-pre-rg/providers/Microsoft.ContainerService/managedClusters/ebok-pre-aks"

# Prod
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-prod-rg/providers/Microsoft.ContainerRegistry/registries/ebok-prod-acr"

az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-prod-rg/providers/Microsoft.ContainerService/managedClusters/ebok-prod-aks"
```

**4. Skonfiguruj OIDC Federated Credentials**

```bash
# Main branch
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Dev environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsDev",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:dev",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Staging environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsStaging",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:staging",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Pre environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsPre",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:pre",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Prod environment
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "GitHubGitOpsProd",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:prod",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

#### GitHub Environments Setup

**Repo**: `gitops` → Settings → Environments

##### Environment: `dev`

**Secrets**:

```
AZURE_CLIENT_ID          = <APP_ID>              # Ten sam dla wszystkich
AZURE_TENANT_ID          = <TENANT_ID>           # Ten sam dla wszystkich
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>     # Ten sam dla wszystkich
```

**Variables**:

```
ACR_NAME                 = ebok-dev-acr
ACR_LOGIN_SERVER         = ebok-dev-acr.azurecr.io
AKS_NAME                 = ebok-dev-aks
AKS_RG                   = ebok-dev-rg
```

**Environment protection rules**: None (auto-deploy)

##### Environment: `staging`

**Secrets**: (identyczne wartości jak dev)

```
AZURE_CLIENT_ID          = <APP_ID>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

**Variables**:

```
ACR_NAME                 = ebok-staging-acr
ACR_LOGIN_SERVER         = ebok-staging-acr.azurecr.io
AKS_NAME                 = ebok-staging-aks
AKS_RG                   = ebok-staging-rg
```

**Environment protection rules**: Required reviewers (opcjonalnie)

##### Environment: `pre`

**Secrets**: (identyczne wartości jak dev/staging)

```
AZURE_CLIENT_ID          = <APP_ID>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

**Variables**:

```
ACR_NAME                 = ebok-pre-acr
ACR_LOGIN_SERVER         = ebok-pre-acr.azurecr.io
AKS_NAME                 = ebok-pre-aks
AKS_RG                   = ebok-pre-rg
```

**Environment protection rules**: Required reviewers (team-leads + ops)

##### Environment: `prod`

**Secrets**: (identyczne wartości jak pozostałe)

```
AZURE_CLIENT_ID          = <APP_ID>
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

**Variables**:

```
ACR_NAME                 = ebok-prod-acr
ACR_LOGIN_SERVER         = ebok-prod-acr.azurecr.io
AKS_NAME                 = ebok-prod-aks
AKS_RG                   = ebok-prod-rg
```

**Environment protection rules**: 

- Required reviewers: ops-team (WYMAGANE)
- Deployment branches: `main` only

#### Plusy i minusy

**Plusy**:

- ✅ Prostsza konfiguracja (jeden SP do zarządzania)
- ✅ Mniej federated credentials (5 zamiast 20)
- ✅ Łatwiejsze troubleshooting
- ✅ Wystarczające dla większości przypadków

**Minusy**:

- ⚠️ Brak pełnej izolacji (SP ma dostęp do wszystkich środowisk)
- ⚠️ Kompromitacja SP = dostęp do wszystkich środowisk
- ⚠️ Może nie spełniać wymagań compliance dla niektórych organizacji

**Zalecane dla**: Małe/średnie zespoły (do ~50 devs), brak strict compliance requirements.

---

### Wariant B: Oddzielny Service Principal per środowisko

**Koncepcja**: 4 oddzielne Service Principals, każdy z dostępem tylko do swojego środowiska.

#### Azure Setup

**1. Utwórz 4 App Registrations + Service Principals**

```bash
# Dev
az ad app create --display-name "GitHubActions-GitOps-Dev"
DEV_APP_ID=$(az ad app list --display-name "GitHubActions-GitOps-Dev" --query [0].appId -o tsv)
az ad sp create --id $DEV_APP_ID
DEV_SP_OBJECT_ID=$(az ad sp list --display-name "GitHubActions-GitOps-Dev" --query [0].id -o tsv)

# Staging
az ad app create --display-name "GitHubActions-GitOps-Staging"
STAGING_APP_ID=$(az ad app list --display-name "GitHubActions-GitOps-Staging" --query [0].appId -o tsv)
az ad sp create --id $STAGING_APP_ID
STAGING_SP_OBJECT_ID=$(az ad sp list --display-name "GitHubActions-GitOps-Staging" --query [0].id -o tsv)

# Pre
az ad app create --display-name "GitHubActions-GitOps-Pre"
PRE_APP_ID=$(az ad app list --display-name "GitHubActions-GitOps-Pre" --query [0].appId -o tsv)
az ad sp create --id $PRE_APP_ID
PRE_SP_OBJECT_ID=$(az ad sp list --display-name "GitHubActions-GitOps-Pre" --query [0].id -o tsv)

# Prod
az ad app create --display-name "GitHubActions-GitOps-Prod"
PROD_APP_ID=$(az ad app list --display-name "GitHubActions-GitOps-Prod" --query [0].appId -o tsv)
az ad sp create --id $PROD_APP_ID
PROD_SP_OBJECT_ID=$(az ad sp list --display-name "GitHubActions-GitOps-Prod" --query [0].id -o tsv)
```

**2. Nadaj uprawnienia RBAC (tylko do odpowiedniego środowiska)**

```bash
SUBSCRIPTION_ID="<your-subscription-id>"

# Dev SP → tylko dev resources
az role assignment create \
  --assignee $DEV_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-dev-rg/providers/Microsoft.ContainerRegistry/registries/ebok-dev-acr"

az role assignment create \
  --assignee $DEV_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-dev-rg/providers/Microsoft.ContainerService/managedClusters/ebok-dev-aks"

# Staging SP → tylko staging resources
az role assignment create \
  --assignee $STAGING_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-staging-rg/providers/Microsoft.ContainerRegistry/registries/ebok-staging-acr"

az role assignment create \
  --assignee $STAGING_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-staging-rg/providers/Microsoft.ContainerService/managedClusters/ebok-staging-aks"

# Pre SP → tylko pre resources
az role assignment create \
  --assignee $PRE_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-pre-rg/providers/Microsoft.ContainerRegistry/registries/ebok-pre-acr"

az role assignment create \
  --assignee $PRE_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-pre-rg/providers/Microsoft.ContainerService/managedClusters/ebok-pre-aks"

# Prod SP → tylko prod resources
az role assignment create \
  --assignee $PROD_SP_OBJECT_ID \
  --role "AcrPush" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-prod-rg/providers/Microsoft.ContainerRegistry/registries/ebok-prod-acr"

az role assignment create \
  --assignee $PROD_SP_OBJECT_ID \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/ebok-prod-rg/providers/Microsoft.ContainerService/managedClusters/ebok-prod-aks"
```

**3. Skonfiguruj OIDC Federated Credentials (per SP)**

```bash
# Dev SP
az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubGitOpsDevMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $DEV_APP_ID --parameters '{
  "name": "GitHubGitOpsDevEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:dev",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Staging SP
az ad app federated-credential create --id $STAGING_APP_ID --parameters '{
  "name": "GitHubGitOpsStagingMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $STAGING_APP_ID --parameters '{
  "name": "GitHubGitOpsStagingEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:staging",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Pre SP
az ad app federated-credential create --id $PRE_APP_ID --parameters '{
  "name": "GitHubGitOpsPreMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $PRE_APP_ID --parameters '{
  "name": "GitHubGitOpsPreEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:pre",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Prod SP
az ad app federated-credential create --id $PROD_APP_ID --parameters '{
  "name": "GitHubGitOpsProdMain",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

az ad app federated-credential create --id $PROD_APP_ID --parameters '{
  "name": "GitHubGitOpsProdEnv",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:funmagsoft/gitops:environment:prod",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

#### GitHub Environments Setup

**Repo**: `gitops` → Settings → Environments

##### Environment: `dev`

**Secrets**:

```
AZURE_CLIENT_ID          = <DEV_APP_ID>          # Unikalny dla dev
AZURE_TENANT_ID          = <TENANT_ID>           # Ten sam dla wszystkich
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>     # Ten sam dla wszystkich
```

**Variables**:

```
ACR_NAME                 = ebok-dev-acr
ACR_LOGIN_SERVER         = ebok-dev-acr.azurecr.io
AKS_NAME                 = ebok-dev-aks
AKS_RG                   = ebok-dev-rg
```

**Environment protection rules**: None

##### Environment: `staging`

**Secrets**:

```
AZURE_CLIENT_ID          = <STAGING_APP_ID>      # Unikalny dla staging
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

**Variables**:

```
ACR_NAME                 = ebok-staging-acr
ACR_LOGIN_SERVER         = ebok-staging-acr.azurecr.io
AKS_NAME                 = ebok-staging-aks
AKS_RG                   = ebok-staging-rg
```

**Environment protection rules**: Required reviewers (opcjonalnie)

##### Environment: `pre`

**Secrets**:

```
AZURE_CLIENT_ID          = <PRE_APP_ID>          # Unikalny dla pre
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

**Variables**:

```
ACR_NAME                 = ebok-pre-acr
ACR_LOGIN_SERVER         = ebok-pre-acr.azurecr.io
AKS_NAME                 = ebok-pre-aks
AKS_RG                   = ebok-pre-rg
```

**Environment protection rules**: Required reviewers (team-leads + ops)

##### Environment: `prod`

**Secrets**:

```
AZURE_CLIENT_ID          = <PROD_APP_ID>         # Unikalny dla prod
AZURE_TENANT_ID          = <TENANT_ID>
AZURE_SUBSCRIPTION_ID    = <SUBSCRIPTION_ID>
```

**Variables**:

```
ACR_NAME                 = ebok-prod-acr
ACR_LOGIN_SERVER         = ebok-prod-acr.azurecr.io
AKS_NAME                 = ebok-prod-aks
AKS_RG                   = ebok-prod-rg
```

**Environment protection rules**: 

- Required reviewers: ops-team (WYMAGANE)
- Deployment branches: `main` only

#### Plusy i minusy

**Plusy**:

- ✅ Pełna izolacja środowisk (dev SP nie ma dostępu do prod)
- ✅ "Least privilege" - każdy SP ma minimum uprawnień
- ✅ Bezpieczniejsze (breach w dev nie wpływa na prod)
- ✅ Compliance-friendly (SOC2, ISO 27001, etc.)
- ✅ Łatwiejsze audyty (jasne rozgraniczenie)

**Minusy**:

- ⚠️ Więcej Service Principals do zarządzania (4 zamiast 1)
- ⚠️ Więcej federated credentials (8 zamiast 5)
- ⚠️ Bardziej skomplikowana konfiguracja początkowa
- ⚠️ Rotacja credentials bardziej pracochłonna

**Zalecane dla**: Duże zespoły (50+ devs), organizacje z wysokimi wymaganiami bezpieczeństwa, strict compliance (finansowe, medyczne, etc.).

---

## 🔧 Zmiany w workflow

### `gitops/.github/workflows/deploy.yml`

**Kluczowe zmiany** (działają dla obu wariantów!):

```yaml
jobs:
  deploy-to-aks:
    name: "Deploy to ${{ github.event.inputs.environment || github.event.client_payload.environment }}"
    runs-on: ubuntu-latest
    
    # ⭐ KLUCZOWE: GitHub Environment
    environment: ${{ github.event.inputs.environment || github.event.client_payload.environment }}
    
    steps:
      # ... (parse inputs, validate app)
      
      - name: Azure Login (OIDC)
        uses: azure/login@v2
        with:
          # GitHub automatycznie podstawi wartości z odpowiedniego environment
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      - name: Azure Container Registry Login
        run: |
          # Variables z environment
          az acr login --name ${{ vars.ACR_NAME }}

      - name: Set up kubectl for AKS
        run: |
          # Variables z environment
          az aks get-credentials \
            --resource-group ${{ vars.AKS_RG }} \
            --name ${{ vars.AKS_NAME }} \
            --overwrite-existing

      - name: Deploy to AKS
        run: |
          cd apps/${{ steps.parse.outputs.app_name }}
          
          # Namespace = environment name
          kubectl create namespace ${{ steps.parse.outputs.environment }} --dry-run=client -o yaml | kubectl apply -f -
          
          helm upgrade --install ${{ steps.parse.outputs.app_name }} . \
            -n ${{ steps.parse.outputs.environment }} \
            -f values-${{ steps.parse.outputs.environment }}.yaml \
            --wait --timeout 5m

      - name: Deployment Summary
        run: |
          echo "### 🚀 Deployment Summary" >> $GITHUB_STEP_SUMMARY
          echo "- **App**: ${{ steps.parse.outputs.app_name }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Environment**: ${{ steps.parse.outputs.environment }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Image Tag**: ${{ steps.parse.outputs.image_tag }}" >> $GITHUB_STEP_SUMMARY
          echo "- **ACR**: ${{ vars.ACR_LOGIN_SERVER }}" >> $GITHUB_STEP_SUMMARY
          echo "- **AKS**: ${{ vars.AKS_NAME }} (RG: ${{ vars.AKS_RG }})" >> $GITHUB_STEP_SUMMARY
          echo "- **Image**: ${{ steps.parse.outputs.acr_server }}/${{ steps.parse.outputs.app_name }}:${{ steps.parse.outputs.image_tag }}" >> $GITHUB_STEP_SUMMARY
```

**Uwaga**: Ten sam kod workflow działa dla obu wariantów! GitHub automatycznie podstawia odpowiednie wartości z environment.

---

## 🐳 Problem: Oddzielne ACR per środowisko

### Wyzwanie

CI w serwisach (greeting-service, hello-service) buduje image i pushuje do ACR. Jeśli każde środowisko ma własne ACR, to:

**Problem 1**: Do którego ACR pushować w CI?  
**Problem 2**: Jak promować image między środowiskami?

### Rozwiązanie A: Push tylko do dev ACR + kopiowanie przy promocji (ZALECANE)

**CI (greeting-service/.github/workflows/cicd.yml)**:

- Zawsze buduje i pushuje do **dev ACR** (`ebok-dev-acr`)
- Triggeruje GitOps deployment tylko do `dev`

**Promocja (dev → staging)**:

- Skrypt `promote.sh` kopiuje image z `ebok-dev-acr` do `ebok-staging-acr`
- Aktualizuje `values-staging.yaml`
- Tworzy PR

**Plusy**:

- ✅ CI prosty (zawsze dev)
- ✅ Explicit promotion (widzisz co i kiedy)
- ✅ Mniej transferu danych w CI

**Minusy**:

- ⚠️ Trzeba zmodyfikować `promote.sh`
- ⚠️ Dodatkowy krok przy promocji

#### Modyfikacja CI serwisów

```yaml
# greeting-service/.github/workflows/cicd.yml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: greeting-service
      acr_name: ebok-dev-acr              # ⭐ Zawsze dev
      acr_login_server: ebok-dev-acr.azurecr.io
    secrets:
      AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
      AZURE_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
      AZURE_SUBSCRIPTION_ID: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

  deploy-to-dev:
    needs: build
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    steps:
      - uses: peter-evans/repository-dispatch@v3
        with:
          token: ${{ secrets.GITOPS_PAT }}
          repository: funmagsoft/gitops
          event-type: deploy
          client-payload: |
            {
              "app_name": "greeting-service",
              "environment": "dev",                      # ⭐ Zawsze dev
              "image_tag": "${{ needs.build.outputs.image_tag }}",
              "acr_server": "ebok-dev-acr.azurecr.io"   # ⭐ Zawsze dev
            }
```

#### Modyfikacja `scripts/promote.sh`

Dodaj kopiowanie image między ACR:

```bash
#!/bin/bash
set -e

SERVICE_NAME=$1
FROM_ENV=$2
TO_ENV=$3

# ... (walidacja argumentów)

# Pobierz tag ze źródła
FROM_FILE="apps/$SERVICE_NAME/values-$FROM_ENV.yaml"
TO_FILE="apps/$SERVICE_NAME/values-$TO_ENV.yaml"
TAG=$(yq eval '.java-service.image.tag' "$FROM_FILE")

echo "🐳 Kopiuję image między ACR..."
echo "   Source: ebok-$FROM_ENV-acr.azurecr.io/$SERVICE_NAME:$TAG"
echo "   Target: ebok-$TO_ENV-acr.azurecr.io/$SERVICE_NAME:$TAG"

# Skopiuj image
az acr import \
  --name "ebok-$TO_ENV-acr" \
  --source "ebok-$FROM_ENV-acr.azurecr.io/$SERVICE_NAME:$TAG" \
  --image "$SERVICE_NAME:$TAG"

echo "✅ Image skopiowany"

# Zaktualizuj values file
yq eval -i ".java-service.image.repository = \"ebok-$TO_ENV-acr.azurecr.io/$SERVICE_NAME\"" "$TO_FILE"
yq eval -i ".java-service.image.tag = \"$TAG\"" "$TO_FILE"

# Commit i push
git checkout -b "promote-$SERVICE_NAME-$TO_ENV-$(date +%Y%m%d-%H%M%S)"
git add "$TO_FILE"
git commit -m "promote: $SERVICE_NAME from $FROM_ENV to $TO_ENV - $TAG"
git push
```

**Wymagania**: SP musi mieć uprawnienia do obu ACR (source i target).

---

### Rozwiązanie B: Multi-push w CI

**CI pushuje ten sam image do wszystkich 4 ACR jednocześnie.**

**Plusy**:

- ✅ Image jest wszędzie od razu
- ✅ Promocja nie wymaga kopiowania

**Minusy**:

- ⚠️ Dłuższy build (~4x push)
- ⚠️ Większe zużycie network/storage
- ⚠️ Bardziej skomplikowany CI

**Modyfikacja `build.yml`**:

```yaml
# github-actions-templates/.github/workflows/build.yml
- name: Push to all ACRs
  run: |
    TAG="${{ steps.short-sha.outputs.sha }}"
    
    # Dev
    az acr login --name ebok-dev-acr
    docker tag ${{ inputs.app_name }}:$TAG ebok-dev-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    docker push ebok-dev-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    
    # Staging
    az acr login --name ebok-staging-acr
    docker tag ${{ inputs.app_name }}:$TAG ebok-staging-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    docker push ebok-staging-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    
    # Pre
    az acr login --name ebok-pre-acr
    docker tag ${{ inputs.app_name }}:$TAG ebok-pre-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    docker push ebok-pre-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    
    # Prod
    az acr login --name ebok-prod-acr
    docker tag ${{ inputs.app_name }}:$TAG ebok-prod-acr.azurecr.io/${{ inputs.app_name }}:$TAG
    docker push ebok-prod-acr.azurecr.io/${{ inputs.app_name }}:$TAG
```

**Nie zalecane** - zbyt duży overhead dla każdego buildu.

---

### Rozwiązanie C: ACR Geo-replication

**Azure ACR może replikować images między regionami automatycznie.**

Jeśli wszystkie środowiska są w tej samej subscription, możesz użyć **jednego ACR Premium** z geo-replication zamiast 4 oddzielnych ACR.

**Plusy**:

- ✅ Jeden ACR (prościej)
- ✅ Automatyczna replikacja
- ✅ Locality (każdy AKS ciągnie z najbliższego replica)

**Minusy**:

- ⚠️ ACR Premium (droższe)
- ⚠️ Nadal jedna "logical" jednostka (brak izolacji)

**Nie rozwiązuje**: Oddzielne ACR per środowisko (wg założenia).

---

## 📊 Porównanie wariantów

| Aspekt | Wariant A (Jeden SP) | Wariant B (Oddzielny SP per env) |
|--------|----------------------|----------------------------------|
| **Service Principals** | 1 | 4 |
| **Federated Credentials** | 5 (main + 4 env) | 8 (2 per env) |
| **GitHub Secrets per env** | Te same wartości | Różne wartości CLIENT_ID |
| **GitHub Variables per env** | Różne (ACR, AKS, RG) | Różne (ACR, AKS, RG) |
| **Izolacja środowisk** | ⚠️ Średnia | ✅ Pełna |
| **Complexity** | ✅ Niska | ⚠️ Średnia |
| **Bezpieczeństwo** | ⚠️ Dobre | ✅ Bardzo dobre |
| **Compliance** | ⚠️ OK dla większości | ✅ Enterprise-ready |
| **Maintenance** | ✅ Łatwy | ⚠️ Średni |
| **Zalecane dla** | Małe/średnie zespoły | Duże zespoły, strict compliance |

---

## 🎯 Moja rekomendacja

### Dla większości przypadków: **Wariant A**

- Jeden Service Principal
- GitHub Environments z różnymi variables (ACR_NAME, AKS_NAME, AKS_RG)
- Push do dev ACR + kopiowanie przy promocji

### Dla enterprise/high-security: **Wariant B**

- Oddzielny Service Principal per środowisko
- GitHub Environments z różnymi secrets (CLIENT_ID) i variables
- Push do dev ACR + kopiowanie przy promocji

### Image strategy (oba warianty):

- **CI**: Push tylko do dev ACR
- **Promotion**: `promote.sh` kopiuje image + aktualizuje values

---

## 📝 Checklist implementacji

### Krok 1: Azure Setup

- [ ] Zdecyduj: Wariant A czy B
- [ ] Utwórz Service Principal(s)
- [ ] Nadaj RBAC do ACR + AKS
- [ ] Skonfiguruj OIDC Federated Credentials

### Krok 2: GitHub Environments

- [ ] Utwórz 4 environments (dev, staging, pre, prod)
- [ ] Dodaj secrets per environment
- [ ] Dodaj variables per environment
- [ ] Skonfiguruj protection rules (prod!)

### Krok 3: Workflows

- [ ] Zaktualizuj `gitops/.github/workflows/deploy.yml`
- [ ] Dodaj `environment:` do job
- [ ] Użyj `${{ vars.ACR_NAME }}`, `${{ vars.AKS_NAME }}`, `${{ vars.AKS_RG }}`

### Krok 4: CI Serwisów

- [ ] Zaktualizuj `build.yml` (jeśli potrzeba)
- [ ] Upewnij się, że CI pushuje do dev ACR
- [ ] Zmodyfikuj `deploy-to-dev` job (repository_dispatch)

### Krok 5: Promotion

- [ ] Zmodyfikuj `scripts/promote.sh` (dodaj `az acr import`)
- [ ] Przetestuj kopiowanie image
- [ ] Przetestuj pełny flow dev → staging → prod

### Krok 6: Dokumentacja

- [ ] Zaktualizuj `gitops/README.md`
- [ ] Zaktualizuj `scripts/README.md`
- [ ] Dodaj przykłady dla zespołu

---

## 🔗 Dodatkowe materiały

- [Azure OIDC with GitHub Actions](https://learn.microsoft.com/en-us/azure/developer/github/connect-from-azure)
- [GitHub Environments](https://docs.github.com/en/actions/deployment/targeting-different-environments/using-environments-for-deployment)
- [ACR Import](https://learn.microsoft.com/en-us/azure/container-registry/container-registry-import-images)
- [AKS RBAC](https://learn.microsoft.com/en-us/azure/aks/concepts-identity)

---

**Autor**: AI Assistant  
**Data**: 2025-11-25  
**Wersja**: 1.0
