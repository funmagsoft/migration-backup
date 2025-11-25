# Naprawa błędu OIDC dla gitops repo

## Problem

Błąd przy uruchamianiu `deploy.yml` w gitops:
```
Error: AADSTS700213: No matching federated identity record found for presented assertion subject 'repo:funmagsoft/gitops:environment:dev'.
```

## Przyczyna

Azure App Registration (Service Principal) **nie ma skonfigurowanych federated credentials** dla repo `gitops`.

GitHub Actions w gitops próbuje uwierzytelnić się z subject:
```
repo:funmagsoft/gitops:environment:dev
```

Ale w Azure masz tylko credentials dla:
- `repo:funmagsoft/hello-service:ref:refs/heads/main`
- `repo:funmagsoft/hello-service:pull_request`
- `repo:funmagsoft/greeting-service:ref:refs/heads/main`
- `repo:funmagsoft/greeting-service:pull_request`

## Rozwiązanie - Opcja 1: Automatyczny skrypt

```bash
cd /Users/marek/workspace/migracja-oe/migration-backup/phase1
bash setup-azure-gitops-credentials.sh
```

Skrypt doda 5 nowych credentials:
1. `repo:funmagsoft/gitops:ref:refs/heads/main` (dla workflow_dispatch bez environment)
2. `repo:funmagsoft/gitops:environment:dev`
3. `repo:funmagsoft/gitops:environment:staging`
4. `repo:funmagsoft/gitops:environment:pre`
5. `repo:funmagsoft/gitops:environment:prod`

## Rozwiązanie - Opcja 2: Ręcznie (krok po kroku)

### 1. Main branch
```bash
az ad app federated-credential create \
  --id 7b8b9347-3536-4fa5-84b8-9272c069d174 \
  --parameters '{
    "name": "GitHubGitOpsMain",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
    "description": "GitHub Actions OIDC for gitops repo main branch",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

### 2. Environment: dev
```bash
az ad app federated-credential create \
  --id 7b8b9347-3536-4fa5-84b8-9272c069d174 \
  --parameters '{
    "name": "GitHubGitOpsEnvDev",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:dev",
    "description": "GitHub Actions OIDC for gitops repo environment dev",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

### 3. Environment: staging
```bash
az ad app federated-credential create \
  --id 7b8b9347-3536-4fa5-84b8-9272c069d174 \
  --parameters '{
    "name": "GitHubGitOpsEnvStaging",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:staging",
    "description": "GitHub Actions OIDC for gitops repo environment staging",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

### 4. Environment: pre
```bash
az ad app federated-credential create \
  --id 7b8b9347-3536-4fa5-84b8-9272c069d174 \
  --parameters '{
    "name": "GitHubGitOpsEnvPre",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:pre",
    "description": "GitHub Actions OIDC for gitops repo environment pre",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

### 5. Environment: prod
```bash
az ad app federated-credential create \
  --id 7b8b9347-3536-4fa5-84b8-9272c069d174 \
  --parameters '{
    "name": "GitHubGitOpsEnvProd",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:prod",
    "description": "GitHub Actions OIDC for gitops repo environment prod",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

## Rozwiązanie - Opcja 3: Przez Azure Portal

1. Otwórz Azure Portal
2. Idź do: **Entra ID** → **App registrations** → Znajdź SP o ID `7b8b9347-3536-4fa5-84b8-9272c069d174`
3. W menu po lewej: **Certificates & secrets**
4. Zakładka: **Federated credentials**
5. Kliknij **Add credential**

Dla każdego z 5 credentials:

**1. Main branch:**
- Organization: `funmagsoft`
- Repository: `gitops`
- Entity type: `Branch`
- Branch name: `main`
- Name: `GitHubGitOpsMain`

**2-5. Environments (dev, staging, pre, prod):**
- Organization: `funmagsoft`
- Repository: `gitops`
- Entity type: `Environment`
- Environment name: `dev` / `staging` / `pre` / `prod`
- Name: `GitHubGitOpsEnvDev` / `GitHubGitOpsEnvStaging` / `GitHubGitOpsEnvPre` / `GitHubGitOpsEnvProd`

## Weryfikacja

Po dodaniu credentials:

```bash
az ad app federated-credential list --id 7b8b9347-3536-4fa5-84b8-9272c069d174 --output table
```

Powinno być **9 credentials** (4 stare + 5 nowych):

```
Name                        Subject
--------------------------  ----------------------------------------------------
GitHubHelloServiceMain      repo:funmagsoft/hello-service:ref:refs/heads/main
GitHubHelloServicePR        repo:funmagsoft/hello-service:pull_request
GitHubActionsPR             repo:funmagsoft/greeting-service:pull_request
GitHubActionsFederation     repo:funmagsoft/greeting-service:ref:refs/heads/main
GitHubGitOpsMain            repo:funmagsoft/gitops:ref:refs/heads/main          ← NOWE
GitHubGitOpsEnvDev          repo:funmagsoft/gitops:environment:dev              ← NOWE
GitHubGitOpsEnvStaging      repo:funmagsoft/gitops:environment:staging          ← NOWE
GitHubGitOpsEnvPre          repo:funmagsoft/gitops:environment:pre              ← NOWE
GitHubGitOpsEnvProd         repo:funmagsoft/gitops:environment:prod             ← NOWE
```

## Test ponowny

Po dodaniu credentials, ponownie uruchom workflow w gitops:

```
GitHub UI → gitops → Actions → Deploy to AKS → Run workflow:
  - app_name: greeting-service
  - environment: dev
  - image_tag: latest
```

Tym razem Azure Login powinien się udać! ✅

## Uwagi

### Dlaczego potrzebuję credentials per environment?

W `deploy.yml` masz:
```yaml
environment: ${{ github.event.client_payload.environment || inputs.environment }}
```

Gdy używasz **GitHub Environments**, subject claim staje się:
```
repo:funmagsoft/gitops:environment:{env_name}
```

Dlatego musisz dodać credential **dla każdego environment osobno**.

### Co jeśli nie chcę używać GitHub Environments?

Możesz usunąć linię `environment:` z workflow i używać tylko credential dla `main`:
```yaml
# Usuń tę linię z deploy.yml:
# environment: ${{ ... }}
```

Wtedy subject będzie zawsze:
```
repo:funmagsoft/gitops:ref:refs/heads/main
```

Ale **tracisz**:
- Protection rules (approval dla prod)
- Osobne secrets per environment

### Czy mogę użyć tego samego SP dla wszystkich repo?

**Tak** - to właśnie robisz. Ten sam Service Principal (`7b8b9347-3536-4fa5-84b8-9272c069d174`) jest używany przez:
- `hello-service`
- `greeting-service`
- `gitops` (nowe)

Po prostu dodajesz kolejne federated credentials do tego samego SP.

## W przypadku problemów

Jeśli nadal masz błąd po dodaniu credentials:
1. Sprawdź, czy `client-id`, `tenant-id`, `subscription-id` w secrets gitops są poprawne
2. Sprawdź, czy SP ma uprawnienia do AKS (Contributor role na Resource Group)
3. Poczekaj 1-2 minuty (propagacja zmian w Azure AD)

