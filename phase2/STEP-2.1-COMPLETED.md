# ✅ Krok 2.1 - Dodanie nowego joba w greeting-service (Dual Mode) - ZAKOŃCZONY

## Data wykonania
2025-11-25

## Co zostało zmienione

### Plik: `greeting-service/.github/workflows/cicd.yml`

**Przed** (27 linii): 1 job
```yaml
jobs:
  run-shared-workflow:
    uses: .../build-and-deploy.yml
```

**Po** (74 linii): 3 joby
```yaml
jobs:
  legacy-build-and-deploy:    # STARY - wyłączony (if: false)
    uses: .../build-and-deploy.yml
  
  build:                      # NOWY - CI only
    uses: .../build.yml
  
  deploy-to-dev:              # NOWY - GitOps trigger
    uses: peter-evans/repository-dispatch@v3
```

**Różnica**: +47 linii

## Struktura nowego workflow

### Job 1: `legacy-build-and-deploy` (FALLBACK)
```yaml
if: false  # WYŁĄCZONY
uses: .../build-and-deploy.yml@main
```

**Status**: Gotowy, ale nieaktywny
**Cel**: Rollback w razie problemów z nowym flow
**Jak włączyć**: Zmień `if: false` → `if: true`

### Job 2: `build` (CI ONLY)
```yaml
uses: .../build.yml@main
with:
  app_name: greeting-service
secrets:
  AZURE_CLIENT_ID: ...
  AZURE_TENANT_ID: ...
  AZURE_SUBSCRIPTION_ID: ...
```

**Wykonuje się**: Na PR i Push
**Output**: `image_tag` (SHORT_SHA)
**Nie wymaga**: AKS credentials (tylko Azure OIDC dla ACR)

### Job 3: `deploy-to-dev` (GITOPS TRIGGER)
```yaml
needs: build
if: github.event_name == 'push'
steps:
  - uses: peter-evans/repository-dispatch@v3
    with:
      token: ${{ secrets.GITOPS_PAT }}
      repository: funmagsoft/gitops
      event-type: deploy
      client-payload:
        app_name: greeting-service
        environment: dev
        image_tag: ${{ needs.build.outputs.image_tag }}
        acr_server: ${{ vars.ACR_LOGIN_SERVER }}
```

**Wykonuje się**: Tylko na push do main (nie na PR)
**Wymaga**: `GITOPS_PAT` secret
**Triggeruje**: `gitops/.github/workflows/deploy.yml`

## Flow porównanie

### STARY FLOW (1 job):
```
Push → build-and-deploy.yml
       ├─ Maven build + test
       ├─ Docker build + push ACR
       └─ Helm deploy do AKS
       
✅ Wszystko w jednym miejscu (greeting-service repo)
```

### NOWY FLOW (2 joby + external):
```
Push → build.yml (job 1)
       ├─ Maven build + test
       ├─ Docker build + push ACR
       └─ Output: image_tag
       
       ↓ needs: build
       
       deploy-to-dev (job 2)
       └─ repository_dispatch → gitops repo
                                 ↓
                                 deploy.yml (gitops)
                                 ├─ Update values-dev.yaml
                                 ├─ Commit to gitops
                                 └─ Helm deploy do AKS

✅ Separacja CI (greeting-service) i CD (gitops)
```

## Secrets/Variables wymagane

### W repo `greeting-service` (NOWE):

| Typ | Nazwa | Wartość | Użycie |
|-----|-------|---------|--------|
| Secret | `GITOPS_PAT` | GitHub PAT with `repo` scope | ⚠️ **DO DODANIA** |
| Variable | `ACR_LOGIN_SERVER` | `myacr.azurecr.io` | Już powinien być |

### Jak utworzyć GITOPS_PAT:

1. GitHub → Settings → Developer settings → Personal access tokens → Tokens (classic)
2. Generate new token
3. Scopes: ✅ `repo` (Full control of private repositories)
4. Skopiuj token
5. W `greeting-service` → Settings → Secrets → New repository secret:
   - Name: `GITOPS_PAT`
   - Value: `ghp_xxx...`

**⚠️ WAŻNE**: Token może być ten sam, co w Kroku 0.3 (jeśli już go masz).

## Pliki utworzone/zmodyfikowane

1. ✅ `greeting-service/.github/workflows/cicd.yml` (27 → 74 linie)
2. ✅ `greeting-service/.github/workflows/MIGRATION-NOTES.md` (145 linii - nowy)

## Rollback plan

### Szybki rollback (w cicd.yml):
```yaml
legacy-build-and-deploy:
  if: true  # ← zmień
build:
  if: false  # ← dodaj
deploy-to-dev:
  if: false  # ← dodaj
```

### Pełny rollback (z backupu):
```bash
cp migration-backup/phase0/greeting-cicd.yml greeting-service/.github/workflows/cicd.yml
git commit -m "rollback: restore original workflow"
git push
```

## Następny krok: 2.2 - Test end-to-end

**Przed testem upewnij się**:
1. ✅ Secret `GITOPS_PAT` jest ustawiony w greeting-service
2. ✅ Variable `ACR_LOGIN_SERVER` jest ustawiony
3. ✅ Workflow `build.yml` istnieje w github-actions-templates

**Test będzie polegał na**:
```
Push do greeting-service/main
  ↓
  Obserwuj 2 workflow:
  1. greeting-service: cicd.yml (build + deploy-to-dev)
  2. gitops: deploy.yml (triggered by repository_dispatch)
  ↓
  Weryfikacja:
  - Czy build się udał?
  - Czy deploy-to-dev wysłał dispatch?
  - Czy workflow w gitops się uruchomił?
  - Czy commit pojawił się w gitops (values-dev.yaml)?
  - Czy pod w AKS się zrestartował?
```

## Status

✅ Krok 2.1 ZAKOŃCZONY
⏳ Gotowy do Kroku 2.2 (Test end-to-end)

**⚠️ Przed wykonaniem Kroku 2.2 upewnij się, że `GITOPS_PAT` jest skonfigurowany!**

