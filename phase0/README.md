# Migration Backup - Phase 0

Backup wykonany przed rozpoczęciem migracji do GitOps.

## Data backupu
2025-11-25

## Zawartość

- `build-and-deploy.yml` - Oryginalny reusable workflow (CI+CD w jednym)
- `greeting-cicd.yml` - Oryginalny workflow dla greeting-service
- `hello-cicd.yml` - Oryginalny workflow dla hello-service

## Jak przywrócić (rollback)

Jeśli migracja pójdzie nie tak, przywróć pliki:

```bash
# Przywróć build-and-deploy.yml
cp migration-backup/phase0/build-and-deploy.yml github-actions-templates/.github/workflows/

# Przywróć cicd.yml dla greeting-service
cp migration-backup/phase0/greeting-cicd.yml greeting-service/.github/workflows/cicd.yml

# Przywróć cicd.yml dla hello-service
cp migration-backup/phase0/hello-cicd.yml hello-service/.github/workflows/cicd.yml

# Commit i push
git add .
git commit -m "rollback: restore workflows from phase0 backup"
git push origin main
```

## Stan systemu w momencie backupu

### Struktura
- github-actions-templates: reusable workflow build-and-deploy.yml
- greeting-service: używa build-and-deploy.yml, deploy do namespace 'dev'
- hello-service: używa build-and-deploy.yml, deploy do namespace 'dev'

### Flow
1. Push do main w serwisie
2. Wywołanie build-and-deploy.yml
3. Maven build + test
4. Docker build + push do ACR
5. Helm deploy do AKS (dev namespace)

### Secrets wymagane w serwisach
- AZURE_CLIENT_ID
- AZURE_TENANT_ID
- AZURE_SUBSCRIPTION_ID
- AKS_RG
- AKS_NAME

### Variables wymagane
- ACR_NAME
- ACR_LOGIN_SERVER

