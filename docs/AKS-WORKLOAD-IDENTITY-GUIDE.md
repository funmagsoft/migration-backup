
# AKS Workload Identity: Step-by-step guide (per-service Managed Identity)

This document explains, step-by-step, how to configure **Azure Workload Identity** so that pods running in AKS can access **Azure Key Vault** (read-only) and **Azure Blob Storage** (read/write) using **one Managed Identity (MI) per Kubernetes service**. It also clarifies the difference between the **GitHub Actions OIDC issuer** and the **AKS OIDC issuer** and shows the correct Federated Identity Credential (FIC) setup for pods in AKS.

> **Assumption & naming conventions (replace with your values):**  
> - Azure subscription: `SUBSCRIPTION_ID`  
> - Resource group for MI and resources: `rg-example`  
> - AKS cluster name: `aks-prod`  
> - Namespace: `my-service`  
> - Kubernetes ServiceAccount: `my-service-sa`  
> - Managed Identity name: `my-service-mi`  
> - Federated credential name: `my-service-fic`  
> - Key Vault name: `my-kv`  
> - Storage account name: `mystorageaccount`  
> - ACR (if needed): `hycomcminternal`

---

## Overview (high level)

1. Create a **User Assigned Managed Identity** (one MI per service).  
1. Assign minimal Azure RBAC to that MI:  
   - `Key Vault Secrets User` scoped to the Key Vault (read secrets).  
   - `Storage Blob Data Contributor` scoped to the Storage Account (read/write blobs).  
1. Retrieve the **AKS OIDC issuer URL** — this is unique per AKS cluster.  
1. Create a Kubernetes **namespace**.
1. Creaet a Kubernetes **ServiceAccount** for each service.
1. Create a **Federated Identity Credential (FIC)** that links the MI to the ServiceAccount using the **AKS OIDC issuer** and the K8s `subject` (`system:serviceaccount:<namespace>:<serviceaccount>`).  
1. Annotate the ServiceAccount with `azure.workload.identity/client-id` (the MI clientId).  
1. Deploy your workload (pod/deployment) using that ServiceAccount; inside the pod, use the Azure SDK's `DefaultAzureCredential` to access Key Vault and Storage — no secrets in code.  

**Important:** CI/CD systems (e.g., GitHub Actions) use a different OIDC issuer (`https://token.actions.githubusercontent.com`) — that issuer is used when you want GitHub Actions to authenticate to Azure. **Do not** use the GitHub issuer for pods in AKS. Use the **AKS OIDC** issuer for pod workload identity.

---

## Step-by-step commands

> Replace placeholder values (`<...>`) with your actual resource names / IDs.

### 0. Set variables (locally / in CI script)

```bash
export SUBSCRIPTION_ID="<SUBSCRIPTION_ID>"
export RG="rg-example"
export AKS_NAME="aks-prod"
export NAMESPACE="my-service"
export SA_NAME="my-service-sa"
export MI_NAME="my-service-mi"
export FIC_NAME="my-service-fic"
export KV_NAME="my-kv"
export SA_STORAGE="mystorageaccount"
```

### 1. (Optional) Login and select subscription

```bash
az login
az account set --subscription "$SUBSCRIPTION_ID"
```

### 2. Create a User Assigned Managed Identity (per service)

```bash
az identity create --name $MI_NAME --resource-group $RG
# capture IDs
MI_CLIENT_ID=$(az identity show -g $RG -n $MI_NAME --query clientId -o tsv)
MI_PRINCIPAL_ID=$(az identity show -g $RG -n $MI_NAME --query principalId -o tsv)
MI_RESOURCE_ID=$(az identity show -g $RG -n $MI_NAME --query id -o tsv)

echo "MI clientId: $MI_CLIENT_ID"
echo "MI principalId: $MI_PRINCIPAL_ID"
echo "MI resourceId: $MI_RESOURCE_ID"
```

### 3. Assign Azure RBAC roles to the Managed Identity

**Key Vault: read-only (secrets)**

```bash
KV_SCOPE="/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG/providers/Microsoft.KeyVault/vaults/$KV_NAME"

az role assignment create \
  --assignee $MI_PRINCIPAL_ID \
  --role "Key Vault Secrets User" \
  --scope "$KV_SCOPE"
```

**Storage Account: read/write (blobs)**

```bash
SA_SCOPE="/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG/providers/Microsoft.Storage/storageAccounts/$SA_STORAGE"

az role assignment create \
  --assignee $MI_PRINCIPAL_ID \
  --role "Storage Blob Data Contributor" \
  --scope "$SA_SCOPE"
```

> Use `--assignee` with the MI **principalId** (not the clientId) when creating role assignments. Use exact resource IDs as the scope for least privilege.

### 4. Retrieve the AKS OIDC issuer URL (very important)

This issuer is **per AKS cluster** and is required for pod FIC creation.

```bash
OIDC_ISSUER=$(az aks show -g $RG -n $AKS_NAME --query "oidcIssuerProfile.issuerUrl" -o tsv)
echo "AKS OIDC issuer: $OIDC_ISSUER"
```

Example value: `https://oidc.prod-aks.azure.com/3b1f5b7c-...`

### 5. Create namespace + Kubernetes ServiceAccount

```bash
kubectl create namespace $NAMESPACE || true

cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: ServiceAccount
metadata:
  name: $SA_NAME
  namespace: $NAMESPACE
EOF
```

### 6. Create Federated Identity Credential (FIC) linking MI ←→ K8s ServiceAccount using AKS issuer

**Important:** `subject` must be `system:serviceaccount:<namespace>:<serviceaccount>`

```bash
az identity federated-credential create \
  --resource-group $RG \
  --identity-name $MI_NAME \
  --name $FIC_NAME \
  --issuer "$OIDC_ISSUER" \
  --subject "system:serviceaccount:$NAMESPACE:$SA_NAME" \
  --audiences "api://AzureADTokenExchange"
```

- `--issuer` → the AKS OIDC issuer (from step 4).  
- `--subject` → exact `system:serviceaccount` string.  
- `--audiences` → usually `api://AzureADTokenExchange` (used by Azure AD token-exchange flow for workload identity).

### 7. Annotate the ServiceAccount with MI clientId

This annotation ties the SA to the MI client id for the in-cluster webhook/admission controller to exchange tokens properly.

```bash
kubectl annotate serviceaccount -n $NAMESPACE $SA_NAME azure.workload.identity/client-id="$MI_CLIENT_ID" --overwrite
```

Alternatively, put this annotation in your Helm values/templates for the chart.

### 8. Use the ServiceAccount in your Deployment (example snippet)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: my-service
  namespace: my-service
spec:
  replicas: 2
  selector:
    matchLabels:
      app: my-service
  template:
    metadata:
      labels:
        app: my-service
    spec:
      serviceAccountName: my-service-sa
      containers:
        - name: my-service
          image: hycomcminternal.azurecr.io/my-service:abc123
          ports:
            - containerPort: 8080
```

### 9. Application code: use DefaultAzureCredential (examples)

**Java (Azure SDK v12+):**

```java
SecretClient client = new SecretClientBuilder()
    .vaultUrl("https://"+ "<your-kv-name>" +".vault.azure.net")
    .credential(new DefaultAzureCredentialBuilder().build())
    .buildClient();

String secret = client.getSecret("my-secret").getValue();
```

**Java Blob Storage (Azure SDK):**

```java
BlobServiceClient blobClient = new BlobServiceClientBuilder()
    .endpoint("https://<storage-account>.blob.core.windows.net")
    .credential(new DefaultAzureCredentialBuilder().build())
    .buildClient();
```

`DefaultAzureCredential` will use the in-cluster Workload Identity to obtain tokens — you do **not** need to provide any client secrets or connection strings in the pod.

### 10. Testing from inside a pod

Run a debug pod that uses the same service account and test connectivity:

```bash
kubectl run -n $NAMESPACE debug --image=mcr.microsoft.com/azure-cli --serviceaccount=$SA_NAME --restart=Never --rm -it -- bash
# inside the pod, install tools if needed and run your app or SDK-based sample
```
If the application can read KeyVault secret and write/read blob, the setup works.

---

## Troubleshooting checklist

- ✅ Confirm `OIDC_ISSUER` is the cluster's `oidcIssuerProfile.issuerUrl` — **not** GitHub's issuer.  
- ✅ Verify the `subject` in FIC exactly matches `system:serviceaccount:<namespace>:<sa>`. Misspelling breaks trust.  
- ✅ Use `az identity show` to get `clientId` and `principalId` and use `principalId` for role assignments.  
- ✅ Check `kubectl describe serviceaccount -n <ns> <sa>` to verify annotation exists.  
- ✅ Check Azure Portal -> Managed Identities -> Federated credentials to see the FIC entry.  
- ✅ For KeyVault: ensure access policies or RBAC model is correctly set (we used RBAC role `Key Vault Secrets User`).  
- ✅ Check Azure Activity Logs and `kubectl logs` of any workload identity webhook/admission controller if tokens are not being exchanged.  

---

## Notes on GitHub Actions vs. AKS Workload Identity

- **GitHub Actions OIDC issuer:** `https://token.actions.githubusercontent.com` — used when GitHub Actions authenticates to Azure (CI/CD). You create a separate FIC on a Managed Identity if you want GitHub workflows to assume that MI. This is different from Workload Identity for **pods** in AKS.
- **AKS OIDC issuer:** retrieved from `az aks show ... --query oidcIssuerProfile.issuerUrl` — used when pods (service accounts) need to assume a Managed Identity. This is the correct issuer to use for FICs that enable pods to use MI.

Do **not** mix these two issuers for the same use case; use the correct one depending on who/what is authenticating.

---

## Example: full script (compact)

> This script is an example; run piecewise and verify values. It does not include error handling for brevity.

```bash
#!/usr/bin/env bash
set -euo pipefail

# Variables (replace)
SUBSCRIPTION_ID="<SUB_ID>"
RG="rg-example"
AKS="aks-prod"
NAMESPACE="my-service"
SA_NAME="my-service-sa"
MI_NAME="my-service-mi"
FIC_NAME="my-service-fic"
KV_NAME="my-kv"
STORAGE_NAME="mystorageaccount"

az account set --subscription "$SUBSCRIPTION_ID"

# 1. Create MI
az identity create --name "$MI_NAME" --resource-group "$RG"
MI_CLIENT_ID=$(az identity show -g $RG -n $MI_NAME --query clientId -o tsv)
MI_PRINCIPAL_ID=$(az identity show -g $RG -n $MI_NAME --query principalId -o tsv)

# 2. Role assignments
KV_SCOPE="/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG/providers/Microsoft.KeyVault/vaults/$KV_NAME"
SA_SCOPE="/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG/providers/Microsoft.Storage/storageAccounts/$STORAGE_NAME"

az role assignment create --assignee $MI_PRINCIPAL_ID --role "Key Vault Secrets User" --scope "$KV_SCOPE"
az role assignment create --assignee $MI_PRINCIPAL_ID --role "Storage Blob Data Contributor" --scope "$SA_SCOPE"

# 3. Get AKS OIDC issuer
OIDC_ISSUER=$(az aks show -g $RG -n $AKS --query "oidcIssuerProfile.issuerUrl" -o tsv)
echo "OIDC issuer: $OIDC_ISSUER"

# 4. Create namespace & SA
kubectl create namespace $NAMESPACE || true
kubectl apply -f - <<EOF
apiVersion: v1
kind: ServiceAccount
metadata:
  name: $SA_NAME
  namespace: $NAMESPACE
EOF

# 5. Create FIC
az identity federated-credential create \
  --resource-group $RG \
  --identity-name $MI_NAME \
  --name $FIC_NAME \
  --issuer "$OIDC_ISSUER" \
  --subject "system:serviceaccount:$NAMESPACE:$SA_NAME" \
  --audiences "api://AzureADTokenExchange"

# 6. Annotate SA
kubectl annotate serviceaccount -n $NAMESPACE $SA_NAME azure.workload.identity/client-id="$MI_CLIENT_ID" --overwrite

echo "Done. MI client ID: $MI_CLIENT_ID"
```

---

## References & docs

- Azure Workload Identity (official): https://learn.microsoft.com/azure/aks/workload-identity-overview  
- Azure CLI `az identity federated-credential`: https://learn.microsoft.com/cli/azure/identity/federated-credential
- Azure Key Vault RBAC & roles: https://learn.microsoft.com/azure/key-vault/general/rbac-guide
- Storage Blob Data roles: https://learn.microsoft.com/azure/role-based-access-control/built-in-roles#storage-roles

---

**Version**: 1.0  
**Last Updated**: 2025-11-26
