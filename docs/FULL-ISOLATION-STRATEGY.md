# Full Isolation Strategy - Structure and Naming Convention

## What is Full Isolation Strategy?

Full Isolation Strategy is a comprehensive security architecture pattern for Azure Workload Identity in AKS where:

1. **Each microservice in each environment gets its own dedicated Managed Identity** (service + environment level isolation)
2. **Each environment has completely isolated infrastructure** (separate Resource Groups, AKS clusters, Key Vaults, Storage Accounts)

This document describes the **maximum security configuration** with complete infrastructure isolation across all environments.

### Architecture Overview (Complete Infrastructure Isolation)

```
Azure Subscription (or Multiple Subscriptions)
│
├── DEV Environment (rg-dev)
│   ├── AKS Cluster: aks-dev (with unique OIDC Issuer)
│   ├── Key Vault: kv-dev
│   ├── Storage Account: sadev
│   └── Managed Identities: {service}-dev-mi (one per service)
│
├── STAGING Environment (rg-staging)
│   ├── AKS Cluster: aks-staging (with unique OIDC Issuer)
│   ├── Key Vault: kv-staging
│   ├── Storage Account: sastaging
│   └── Managed Identities: {service}-staging-mi (one per service)
│
├── PRE Environment (rg-pre)
│   ├── AKS Cluster: aks-pre (with unique OIDC Issuer)
│   ├── Key Vault: kv-pre
│   ├── Storage Account: sapre
│   └── Managed Identities: {service}-pre-mi (one per service)
│
└── PROD Environment (rg-prod)
    ├── AKS Cluster: aks-prod (with unique OIDC Issuer)
    ├── Key Vault: kv-prod
    ├── Storage Account: saprod
    └── Managed Identities: {service}-prod-mi (one per service)
```

**Key Points:**

- Each environment is **completely isolated** at infrastructure level
- No shared infrastructure between environments (no shared AKS, KV, or SA)
- Each AKS cluster has its own **unique OIDC Issuer**
- Managed Identities can only access resources within their own Resource Group
- Maximum security with zero cross-environment access possible

### Core Principle

Instead of sharing Managed Identities across services or environments, every combination of service and environment receives a unique identity with its own specific permissions.
Formula: Number of Managed Identities = Services × Environments
Example: 20 services × 4 environments (dev, staging, pre, prod) = 80 Managed Identities.

### Why Full Isolation?

#### Security Benefits:

* Zero Trust Architecture: Each workload has only the minimum permissions it needs
* Blast Radius Minimization: Compromise of one service in dev doesn't expose prod resources
* Environment Separation: Dev cannot access staging/prod secrets or storage
* Service Separation: Service A cannot read Service B's secrets, even in the same environment
* Granular Access Control: Each MI can have different permissions (prod read-only, dev read-write)

#### Compliance Benefits:

* Audit Trail: Clear tracking of which service accessed which resource
* Principle of Least Privilege: Enforced at the identity level
* SOC2/ISO27001 Compliance: Meets security control requirements
* Segregation of Duties: Clear boundaries between environments

#### Key Components per Service per Environment:

* Managed Identity (Azure): {service}-{env}-mi
* Federated Identity Credential (Azure): Links MI to Kubernetes
* ServiceAccount (Kubernetes): Pod's identity in cluster
* RBAC Roles (Azure): Specific permissions to Key Vault, Storage, etc.

## Naming Convention for greeting-service

### **Infrastructure per Environment (Complete Isolation):**

```
DEV Environment:
├─ Resource Group: rg-dev or rg-{project}-dev
├─ AKS Cluster: aks-dev
├─ Key Vault: kv-dev (e.g., hycomcminternal-dev-kv)
├─ Storage Account: sadev (e.g., hycomcminternaldev)
└─ OIDC Issuer: https://oidc.prod-aks.azure.com/{dev-cluster-specific-id}

STAGING Environment:
├─ Resource Group: rg-staging or rg-{project}-staging
├─ AKS Cluster: aks-staging
├─ Key Vault: kv-staging (e.g., hycomcminternal-staging-kv)
├─ Storage Account: sastaging (e.g., hycomcminternalstaging)
└─ OIDC Issuer: https://oidc.prod-aks.azure.com/{staging-cluster-specific-id}

PRE Environment:
├─ Resource Group: rg-pre or rg-{project}-pre
├─ AKS Cluster: aks-pre
├─ Key Vault: kv-pre (e.g., hycomcminternal-pre-kv)
├─ Storage Account: sapre (e.g., hycomcminternalpre)
└─ OIDC Issuer: https://oidc.prod-aks.azure.com/{pre-cluster-specific-id}

PROD Environment:
├─ Resource Group: rg-prod or rg-{project}-prod
├─ AKS Cluster: aks-prod
├─ Key Vault: kv-prod (e.g., hycomcminternal-prod-kv)
├─ Storage Account: saprod (e.g., hycomcminternalprod)
└─ OIDC Issuer: https://oidc.prod-aks.azure.com/{prod-cluster-specific-id}
```

### **Azure Resources per Environment:**

```
DEV (in rg-dev):
├─ Managed Identity: greeting-service-dev-mi
├─ Federated Identity Credential: greeting-service-dev-aks-fic
├─ Key Vault Secrets (in kv-dev):
│   ├─ greeting-db-user (no suffix needed - separate KV)
│   └─ greeting-db-password
└─ Blob Storage Container (in sadev):
    └─ greeting-container (no suffix needed - separate SA)

STAGING (in rg-staging):
├─ Managed Identity: greeting-service-staging-mi
├─ Federated Identity Credential: greeting-service-staging-aks-fic
├─ Key Vault Secrets (in kv-staging):
│   ├─ greeting-db-user
│   └─ greeting-db-password
└─ Blob Storage Container (in sastaging):
    └─ greeting-container

PRE (in rg-pre):
├─ Managed Identity: greeting-service-pre-mi
├─ Federated Identity Credential: greeting-service-pre-aks-fic
├─ Key Vault Secrets (in kv-pre):
│   ├─ greeting-db-user
│   └─ greeting-db-password
└─ Blob Storage Container (in sapre):
    └─ greeting-container

PROD (in rg-prod):
├─ Managed Identity: greeting-service-prod-mi
├─ Federated Identity Credential: greeting-service-prod-aks-fic
├─ Key Vault Secrets (in kv-prod):
│   ├─ greeting-db-user
│   └─ greeting-db-password
└─ Blob Storage Container (in saprod):
    └─ greeting-container
```

### **Kubernetes Resources (per AKS cluster):**

```
AKS-DEV Cluster (in rg-dev):
├─ Namespace: dev (or default)
├─ ServiceAccount: greeting-service-sa
└─ Deployment: greeting-service

AKS-STAGING Cluster (in rg-staging):
├─ Namespace: staging (or default)
├─ ServiceAccount: greeting-service-sa
└─ Deployment: greeting-service

AKS-PRE Cluster (in rg-pre):
├─ Namespace: pre (or default)
├─ ServiceAccount: greeting-service-sa
└─ Deployment: greeting-service

AKS-PROD Cluster (in rg-prod):
├─ Namespace: prod (or default)
├─ ServiceAccount: greeting-service-sa
└─ Deployment: greeting-service
```

**Note:** Since each environment has its own AKS cluster, you can use a simple namespace like `default` or a standard name like `apps` instead of environment-specific names.

---

## Naming Convention - Pattern

| Object Type | Pattern | Example | Location |
|-------------|---------|----------|----------|
| **Resource Group** | `rg-{env}` or `rg-{project}-{env}` | `rg-dev` | Azure Subscription |
| **AKS Cluster** | `aks-{env}` | `aks-dev` | In rg-{env} |
| **Key Vault** | `{prefix}-{env}-kv` | `hycomcminternal-dev-kv` | In rg-{env} |
| **Storage Account** | `{prefix}{env}` | `hycomcminternaldev` | In rg-{env} |
| **Managed Identity** | `{service}-{env}-mi` | `greeting-service-dev-mi` | In rg-{env} |
| **Federated Credential** | `{service}-{env}-aks-fic` | `greeting-service-dev-aks-fic` | Linked to MI |
| **Kubernetes Namespace** | `{env}` or `apps` or `default` | `dev` or `apps` | In aks-{env} |
| **Kubernetes ServiceAccount** | `{service}-sa` | `greeting-service-sa` | In namespace |
| **Blob Container** | `{service}-container` | `greeting-container` | In sa{env} |
| **Key Vault Secret** | `{service}-{secret-name}` | `greeting-db-user` | In {env}-kv |
| **Deployment** | `{service}` | `greeting-service` | In namespace |

---

## Steps to Execute (in order)

### **PHASE 1: Infrastructure Verification (per environment)**

#### **Step 1: Verify DEV environment infrastructure**

- Verify Resource Group `rg-dev` exists
- Verify AKS cluster `aks-dev` exists and has OIDC Issuer enabled
- Verify Key Vault `kv-dev` (e.g., `hycomcminternal-dev-kv`) exists
- Verify Storage Account `sadev` (e.g., `hycomcminternaldev`) exists
- Retrieve and save DEV AKS OIDC Issuer URL (unique to this cluster)
- Check if you have permissions to create Managed Identity in `rg-dev`
- Check if Resource Provider `Microsoft.ManagedIdentity` is registered

#### **Step 1a: Verify STAGING environment infrastructure**

- Verify Resource Group `rg-staging` exists
- Verify AKS cluster `aks-staging` exists and has OIDC Issuer enabled
- Verify Key Vault `kv-staging` exists
- Verify Storage Account `sastaging` exists
- Retrieve and save STAGING AKS OIDC Issuer URL (different from dev)

#### **Step 1b: Verify PRE environment infrastructure**

- Verify Resource Group `rg-pre` exists
- Verify AKS cluster `aks-pre` exists and has OIDC Issuer enabled
- Verify Key Vault `kv-pre` exists
- Verify Storage Account `sapre` exists
- Retrieve and save PRE AKS OIDC Issuer URL

#### **Step 1c: Verify PROD environment infrastructure**

- Verify Resource Group `rg-prod` exists
- Verify AKS cluster `aks-prod` exists and has OIDC Issuer enabled
- Verify Key Vault `kv-prod` exists
- Verify Storage Account `saprod` exists
- Retrieve and save PROD AKS OIDC Issuer URL

#### **Step 2: Create Key Vault secrets in DEV Key Vault**

- In Key Vault `kv-dev` create secrets:
  - `greeting-db-user` with DB username value (no env suffix needed)
  - `greeting-db-password` with DB password value
- Save created secret names

#### **Step 2a: Create Key Vault secrets in STAGING Key Vault**

- In Key Vault `kv-staging` create the same secrets:
  - `greeting-db-user`
  - `greeting-db-password`

#### **Step 2b: Create Key Vault secrets in PRE Key Vault**

- In Key Vault `kv-pre` create secrets

#### **Step 2c: Create Key Vault secrets in PROD Key Vault**

- In Key Vault `kv-prod` create secrets

#### **Step 3: Create Blob Storage container in DEV Storage Account**

- In Storage Account `sadev` create container:
  - `greeting-container` (no env suffix needed - separate SA per env)
- Set private access level
- Save container name

#### **Step 3a: Create Blob Storage container in STAGING Storage Account**

- In Storage Account `sastaging` create container:
  - `greeting-container`

#### **Step 3b: Create Blob Storage container in PRE Storage Account**

- In Storage Account `sapre` create container:
  - `greeting-container`

#### **Step 3c: Create Blob Storage container in PROD Storage Account**

- In Storage Account `saprod` create container:
  - `greeting-container`

---

### **PHASE 2: DEV Environment Configuration**

#### **Step 4: Create Managed Identity for dev**

- Name: `greeting-service-dev-mi`
- Resource Group: `rg-dev` (dedicated to dev environment)
- Location: same as `rg-dev`
- Save: `clientId`, `principalId`, `resourceId`

#### **Step 5: Grant MI permissions to DEV Key Vault**

- Role: `Key Vault Secrets User`
- Scope: `/subscriptions/{sub}/resourceGroups/rg-dev/providers/Microsoft.KeyVault/vaults/kv-dev`
- Assignee: `principalId` from step 4
- Verify role assignment
- Test: MI can now read secrets from dev Key Vault only

#### **Step 6: Grant MI permissions to DEV Blob Storage**

- Role: `Storage Blob Data Contributor`
- Scope: `/subscriptions/{sub}/resourceGroups/rg-dev/providers/Microsoft.Storage/storageAccounts/sadev/blobServices/default/containers/greeting-container`
- Assignee: `principalId` from step 4
- Verify role assignment
- Test: MI can now read/write to dev Storage Account only

#### **Step 7: Create Federated Identity Credential (dev)**

- Name: `greeting-service-dev-aks-fic`
- Resource Group: `rg-dev`
- Identity Name: `greeting-service-dev-mi`
- Issuer: DEV AKS OIDC Issuer URL from step 1 (specific to aks-dev cluster)
- Subject: `system:serviceaccount:dev:greeting-service-sa` (or `system:serviceaccount:apps:greeting-service-sa` if using apps namespace)
- Audiences: `api://AzureADTokenExchange`
- Verify FIC creation

---

### **PHASE 3: Kubernetes DEV Configuration**

#### **Step 8: Connect to DEV AKS cluster**

- Get credentials: connect to `aks-dev` in `rg-dev`
- Verify connection to correct cluster
- Check current context points to dev cluster

#### **Step 9: Create namespace in DEV cluster**

- Name: `dev` (or `apps` or use `default`)
- Add labels for environment identification
- Verify creation

#### **Step 10: Create ServiceAccount in DEV namespace**

- Name: `greeting-service-sa`
- Namespace: `dev` (or chosen namespace)
- Annotation: `azure.workload.identity/client-id` = clientId from step 4
- Label: `azure.workload.identity/use: "true"`
- Verify annotations are correctly set

---

### **PHASE 4: GitOps/Helm Configuration for DEV**

#### **Step 11: Update values-dev.yaml**

- Set: `serviceAccountName: "greeting-service-sa"`
- Add env var: `AZURE_KEYVAULT_URL: "https://kv-dev.vault.azure.net"` (DEV Key Vault URL)
- Add env var: `AZURE_STORAGE_ACCOUNT_NAME: "sadev"` (DEV storage account name)
- Add env var: `AZURE_STORAGE_CONTAINER_NAME: "greeting-container"` (no suffix - isolated SA)
- Add env var: `AZURE_ENV: "dev"` (optional, for logging)

#### **Step 12: Update application code (if needed)**

- Secret names without env suffix: `greeting-db-user`, `greeting-db-password` (because separate KV per env)
- Container name without env suffix: `greeting-container` (because separate SA per env)
- Verify configuration points to correct DEV resources

---

### **PHASE 5: STAGING Environment Configuration**

#### **Step 13: Create Managed Identity for staging**

- Name: `greeting-service-staging-mi`
- Resource Group: `rg-staging` (separate from dev)
- Location: same as `rg-staging`
- Save: `clientId`, `principalId`, `resourceId`

#### **Step 14: Grant MI permissions to STAGING Key Vault**

- Role: `Key Vault Secrets User`
- Scope: `/subscriptions/{sub}/resourceGroups/rg-staging/providers/Microsoft.KeyVault/vaults/kv-staging`
- Assignee: `principalId` from step 13
- Verify role assignment
- Test: MI can only access staging Key Vault, not dev

#### **Step 15: Grant MI permissions to STAGING Blob Storage**

- Role: `Storage Blob Data Contributor`
- Scope: `/subscriptions/{sub}/resourceGroups/rg-staging/providers/Microsoft.Storage/storageAccounts/sastaging/blobServices/default/containers/greeting-container`
- Assignee: `principalId` from step 13
- Verify role assignment

#### **Step 16: Create Federated Credential (staging)**

- Name: `greeting-service-staging-aks-fic`
- Resource Group: `rg-staging`
- Identity Name: `greeting-service-staging-mi`
- Issuer: STAGING AKS OIDC Issuer URL from step 1a (different from dev!)
- Subject: `system:serviceaccount:staging:greeting-service-sa`
- Audiences: `api://AzureADTokenExchange`
- Verify FIC creation

#### **Step 17: Connect to STAGING AKS cluster**

- Get credentials: connect to `aks-staging` in `rg-staging`
- Verify connection to staging cluster (different from dev)
- Check current context

#### **Step 18: Create namespace in STAGING cluster**

- Name: `staging` (or `apps` or use `default`)
- Add labels for environment identification

#### **Step 19: Create ServiceAccount in STAGING namespace**

- Name: `greeting-service-sa`
- Namespace: `staging`
- Annotation: `azure.workload.identity/client-id` = clientId from step 13
- Label: `azure.workload.identity/use: "true"`

#### **Step 20: Update values-staging.yaml**

- serviceAccountName: `greeting-service-sa`
- AZURE_KEYVAULT_URL: `https://kv-staging.vault.azure.net`
- AZURE_STORAGE_ACCOUNT_NAME: `sastaging`
- AZURE_STORAGE_CONTAINER_NAME: `greeting-container` (no suffix)
- AZURE_ENV: `staging`

---

### **PHASE 6: PRE Environment Configuration**

#### **Step 21: Create Managed Identity for pre**

- Name: `greeting-service-pre-mi`
- Resource Group: `rg-pre` (separate from dev and staging)
- Location: same as `rg-pre`
- Save: `clientId`, `principalId`, `resourceId`

#### **Step 22: Grant MI permissions to PRE Key Vault**

- Role: `Key Vault Secrets User`
- Scope: `/subscriptions/{sub}/resourceGroups/rg-pre/providers/Microsoft.KeyVault/vaults/kv-pre`
- Assignee: `principalId` from step 21
- Verify role assignment

#### **Step 23: Grant MI permissions to PRE Blob Storage**

- Role: `Storage Blob Data Contributor` (or `Storage Blob Data Reader` if read-only)
- Scope: `/subscriptions/{sub}/resourceGroups/rg-pre/providers/Microsoft.Storage/storageAccounts/sapre/blobServices/default/containers/greeting-container`
- Assignee: `principalId` from step 21
- Consider more restrictive permissions for pre-production
- Verify role assignment

#### **Step 24: Create Federated Credential (pre)**

- Name: `greeting-service-pre-aks-fic`
- Resource Group: `rg-pre`
- Identity Name: `greeting-service-pre-mi`
- Issuer: PRE AKS OIDC Issuer URL from step 1b (different from dev and staging!)
- Subject: `system:serviceaccount:pre:greeting-service-sa`
- Audiences: `api://AzureADTokenExchange`
- Verify FIC creation

#### **Step 25: Connect to PRE AKS cluster**

- Get credentials: connect to `aks-pre` in `rg-pre`
- Verify connection to pre cluster
- Check current context

#### **Step 26: Create namespace in PRE cluster**

- Name: `pre` (or `apps` or use `default`)
- Add labels for environment identification

#### **Step 27: Create ServiceAccount in PRE namespace**

- Name: `greeting-service-sa`
- Namespace: `pre`
- Annotation: `azure.workload.identity/client-id` = clientId from step 21
- Label: `azure.workload.identity/use: "true"`

#### **Step 28: Update values-pre.yaml**

- serviceAccountName: `greeting-service-sa`
- AZURE_KEYVAULT_URL: `https://kv-pre.vault.azure.net`
- AZURE_STORAGE_ACCOUNT_NAME: `sapre`
- AZURE_STORAGE_CONTAINER_NAME: `greeting-container`
- AZURE_ENV: `pre`

---

### **PHASE 7: PROD Environment Configuration (with additional security)**

#### **Step 29: Create Managed Identity for prod**

- Name: `greeting-service-prod-mi`
- Resource Group: `rg-prod` (completely isolated from all other environments)
- Location: same as `rg-prod`
- Save: `clientId`, `principalId`, `resourceId`

#### **Step 30: Grant MI permissions to PROD Key Vault**

- Role: `Key Vault Secrets User` (read-only by default)
- Scope: `/subscriptions/{sub}/resourceGroups/rg-prod/providers/Microsoft.KeyVault/vaults/kv-prod`
- Assignee: `principalId` from step 29
- **Important:** Double-check scope is PROD only
- Verify role assignment
- Test: MI can only access prod Key Vault

#### **Step 31: Grant MI permissions to PROD Blob Storage**

- Role: `Storage Blob Data Reader` (read-only recommended for production)
  - OR `Storage Blob Data Contributor` if application needs write access
- Scope: `/subscriptions/{sub}/resourceGroups/rg-prod/providers/Microsoft.Storage/storageAccounts/saprod/blobServices/default/containers/greeting-container`
- Assignee: `principalId` from step 29
- **Important:** Use least privilege - read-only if possible
- Verify role assignment

#### **Step 32: Create Federated Credential (prod)**

- Name: `greeting-service-prod-aks-fic`
- Resource Group: `rg-prod`
- Identity Name: `greeting-service-prod-mi`
- Issuer: PROD AKS OIDC Issuer URL from step 1c (unique to prod cluster!)
- Subject: `system:serviceaccount:prod:greeting-service-sa`
- Audiences: `api://AzureADTokenExchange`
- Verify FIC creation
- **Important:** Double-check issuer is from PROD cluster only

#### **Step 33: Connect to PROD AKS cluster**

- Get credentials: connect to `aks-prod` in `rg-prod`
- Verify connection to prod cluster (completely separate from all others)
- Check current context
- **Important:** Ensure you're on PROD cluster before making changes

#### **Step 34: Create namespace in PROD cluster**

- Name: `prod` (or `apps` or use `default`)
- Add labels for environment identification
- Apply additional security policies (Pod Security Standards, Network Policies)
- Consider namespace resource quotas

#### **Step 35: Create ServiceAccount in PROD namespace**

- Name: `greeting-service-sa`
- Namespace: `prod`
- Annotation: `azure.workload.identity/client-id` = clientId from step 29
- Label: `azure.workload.identity/use: "true"`
- Verify annotations

#### **Step 36: Update values-prod.yaml**

- serviceAccountName: `greeting-service-sa`
- AZURE_KEYVAULT_URL: `https://kv-prod.vault.azure.net`
- AZURE_STORAGE_ACCOUNT_NAME: `saprod`
- AZURE_STORAGE_CONTAINER_NAME: `greeting-container`
- AZURE_ENV: `prod`
- Higher resource limits (e.g., 1Gi memory, 500m CPU)
- More replicas (e.g., 3 for HA)
- Production-grade configuration

---

### **PHASE 8: Testing per environment (on separate clusters)**

#### **Step 37: Deploy to DEV cluster**

- Connect to `aks-dev` cluster
- Commit changes in GitOps repo (values-dev.yaml)
- Trigger deployment pipeline for dev
- Monitor pod startup in dev namespace
- Check pod logs for MI authentication

#### **Step 38: Test DEV connectivity and isolation**

- Connect to `aks-dev` cluster
- Port-forward or Ingress to greeting-service
- Test endpoint: `GET /azure/health` → verify KV and Storage are healthy
- Test endpoint: `GET /azure/config` → should return secrets from `kv-dev`
- Test endpoint: `POST /azure/blobs/test-file.txt` → upload to `sadev`
- Test endpoint: `GET /azure/blobs/test-file.txt` → download from `sadev`
- **Verify:** Check logs show connection to `kv-dev` and `sadev` only
- **Verify:** File uploaded to correct Storage Account (check in Azure Portal)

#### **Step 39: Deploy to STAGING cluster**

- Connect to `aks-staging` cluster (different from dev!)
- Promote tag from dev to staging (in GitOps)
- Deploy to staging namespace
- Monitor deployment on staging cluster

#### **Step 40: Test STAGING connectivity and isolation**

- Connect to `aks-staging` cluster
- Similar tests as dev
- Test endpoint: `GET /azure/config` → should return secrets from `kv-staging`
- Test blob operations → should use `sastaging`
- **Verify:** Check logs show connection to staging resources only
- **Verify:** Cannot access dev resources from staging cluster

#### **Step 41: Deploy to PRE cluster**

- Connect to `aks-pre` cluster
- Promote to pre with review process
- Deploy to pre namespace

#### **Step 42: Test PRE connectivity and isolation**

- Connect to `aks-pre` cluster
- Integration tests against pre environment
- Verify separation from dev/staging
- Test endpoint: `GET /azure/config` → should return secrets from `kv-pre`
- **Verify:** Pre resources isolated from all other environments

#### **Step 43: Deploy to PROD cluster**

- Connect to `aks-prod` cluster
- Promote to prod (with approval and change management)
- Blue-green or canary deployment
- Extra validation before full rollout

#### **Step 44: Test PROD connectivity and isolation**

- Connect to `aks-prod` cluster
- Smoke tests only (minimal disruption)
- Test endpoint: `GET /azure/health` → verify connectivity
- Test endpoint: `GET /azure/config` → should return secrets from `kv-prod` only
- **Important:** Verify only prod resources are accessible
- **Don't test write operations if prod has read-only permissions**
- Monitor production metrics and alerts

---

### **PHASE 9: Security Verification (Infrastructure Isolation)**

#### **Step 45: Test isolation between environments (cross-environment)**

- Connect to `aks-dev` cluster
- From pod in dev cluster, attempt to access PROD resources:
  - Try to read secret from `kv-prod` → should fail (no permissions)
  - Try to access blob in `saprod` → should fail (no permissions)
  - Try to use prod MI → should fail (different OIDC issuer)
- **Expected:** Complete isolation - dev pods cannot access any prod resources
- **Verify:** Check Azure Activity Logs - no unauthorized access attempts succeed

#### **Step 46: Test isolation within same environment (cross-service)**

- In `aks-dev` cluster, deploy hello-service with its own MI (`hello-service-dev-mi`)
- Verify greeting-service cannot:
  - Use hello-service MI credentials
  - Access hello-service specific secrets
  - Access hello-service specific storage container
- **Expected:** Service-level isolation even within same environment
- Verify each service ServiceAccount has different MI clientId annotation

#### **Step 47: Test complete infrastructure isolation**

- Verify each environment is completely isolated:
  - Dev MI (`greeting-service-dev-mi`) can only access resources in `rg-dev`
  - Staging MI can only access resources in `rg-staging`
  - Pre MI can only access resources in `rg-pre`
  - Prod MI can only access resources in `rg-prod`
- Test cross-resource group access attempts → should all fail
- **Expected:** No environment can access another environment's infrastructure

#### **Step 48: Permissions audit across all environments**

- For each MI in each environment check assigned roles:
  - `greeting-service-dev-mi`: roles in rg-dev only
  - `greeting-service-staging-mi`: roles in rg-staging only
  - `greeting-service-pre-mi`: roles in rg-pre only
  - `greeting-service-prod-mi`: roles in rg-prod only (potentially read-only)
- Verify principle of least privilege
- Document all permissions in security matrix
- Verify no cross-environment permissions exist

---

### **PHASE 10: Documentation and Automation**

#### **Step 49: Infrastructure documentation**

- Create README file describing complete infrastructure isolation:
  - Document all 4 environments with their Resource Groups
  - Document all 4 AKS clusters with their OIDC issuers
  - Document all 4 Key Vaults with their URLs
  - Document all 4 Storage Accounts with their names
- Document MI structure per environment
- Document naming conventions
- Add architecture diagram showing complete separation
- Document which Azure Subscription each environment is in (if multiple subscriptions)

#### **Step 50: Backup configuration per environment**

- For DEV environment (`rg-dev`):
  - Export all MI configurations
  - Save FICs list
  - Backup role assignments
  - Document AKS OIDC issuer
- Repeat for STAGING, PRE, PROD environments
- Store backups in version control (GitOps repo)
- Create restoration runbook

#### **Step 51: Prepare automation script for next services**

- Parameterize all names (service, environments, RGs, etc.)
- Script should handle:
  - Creating MI in correct RG per environment
  - Creating FIC with correct OIDC issuer per cluster
  - Assigning roles to correct KV/SA per environment
  - Switching kubectl context to correct cluster
  - Creating SA in correct cluster
- Loop for 4 environments with environment-specific variables
- Add error handling and validation
- Test with a second service (e.g., hello-service)

#### **Step 52: Troubleshooting runbook per environment**

- MI problem diagnosis procedure:
  - Check MI exists in correct RG
  - Verify FIC has correct issuer (cluster-specific)
  - Verify role assignments to correct resources
  - Check pod can authenticate to correct cluster
- FIC verification checklist per environment
- Logs to check in each cluster
- Common issues with multi-cluster setup
- How to verify you're connected to correct cluster/environment

---

## Summary of objects for greeting-service (Complete Infrastructure Isolation)

| Environment | Resource Group | AKS Cluster | Key Vault | Storage Account | MI | FIC | ServiceAccount | Container | Secrets (in KV) |
|------------|----------------|-------------|-----------|-----------------|----|----|----------------|-----------|----------------|
| **dev** | `rg-dev` | `aks-dev` | `kv-dev` | `sadev` | `greeting-service-dev-mi` | `greeting-service-dev-aks-fic` | `dev/greeting-service-sa` | `greeting-container` | `greeting-db-*` |
| **staging** | `rg-staging` | `aks-staging` | `kv-staging` | `sastaging` | `greeting-service-staging-mi` | `greeting-service-staging-aks-fic` | `staging/greeting-service-sa` | `greeting-container` | `greeting-db-*` |
| **pre** | `rg-pre` | `aks-pre` | `kv-pre` | `sapre` | `greeting-service-pre-mi` | `greeting-service-pre-aks-fic` | `pre/greeting-service-sa` | `greeting-container` | `greeting-db-*` |
| **prod** | `rg-prod` | `aks-prod` | `kv-prod` | `saprod` | `greeting-service-prod-mi` | `greeting-service-prod-aks-fic` | `prod/greeting-service-sa` | `greeting-container` | `greeting-db-*` |

### Per Service Totals:
- **Azure per service:** 4 MI + 4 FIC + 4 containers + ~8 secrets = ~20 objects
- **Kubernetes per service:** 4 ServiceAccounts + 4 Deployments = 8 objects
- **Total per service:** ~28 objects across all environments

### Infrastructure (shared across all services):
- **4 Resource Groups** (one per environment)
- **4 AKS Clusters** (one per environment, each with unique OIDC issuer)
- **4 Key Vaults** (one per environment)
- **4 Storage Accounts** (one per environment)

### For 20 Services:
- **Azure objects:** 20 services × (4 MI + 4 FIC + 4 containers) = 240 objects
- **Kubernetes objects:** 20 services × (4 SA + 4 Deployments) = 160 objects
- **Total:** ~400 objects across all services and environments
- **Infrastructure:** 4 RG + 4 AKS + 4 KV + 4 SA = 16 shared infrastructure components

**Note:** This is the gold standard for production security with complete infrastructure isolation. Everything is automatable with IaC (Terraform/Bicep).

---

## Execution Order (high-level)

### Prerequisites:
- ✅ 4 Resource Groups created (rg-dev, rg-staging, rg-pre, rg-prod)
- ✅ 4 AKS Clusters deployed with OIDC Issuer enabled
- ✅ 4 Key Vaults created (one per RG)
- ✅ 4 Storage Accounts created (one per RG)

### Execution Steps:
1. **Infrastructure Verification** (steps 1-3): Verify all 4 environments, retrieve OIDC issuers, create secrets/containers
2. **DEV Environment** (steps 4-12): Complete configuration for dev (MI, permissions, FIC, K8s SA, Helm)
3. **STAGING Environment** (steps 13-20): Replicate for staging with staging-specific resources
4. **PRE Environment** (steps 21-28): Replicate for pre with pre-specific resources
5. **PROD Environment** (steps 29-36): Replicate for prod with enhanced security
6. **Testing** (steps 37-44): Deploy and test on each cluster independently
7. **Security Validation** (steps 45-48): Test complete isolation (cross-environment, cross-service)
8. **Documentation** (steps 49-52): Document infrastructure, backup configs, create automation

### Time Estimates:

**Manual execution per service:**
- First service (learning + setup): ~4-6 hours
- Subsequent services (with template): ~2-3 hours per service

**Automated execution (with IaC - Terraform/Bicep):**
- Infrastructure setup (one-time): ~2-4 hours to write IaC
- Per service deployment: ~5-10 minutes

**Recommendation:** After manually configuring 1-2 services, invest time in automation. The ROI becomes positive after ~5 services.

