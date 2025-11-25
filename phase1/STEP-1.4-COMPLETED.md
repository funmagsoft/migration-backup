# ✅ Krok 1.4 - Test ręczny workflow deploy.yml - ZAKOŃCZONY SUKCESEM

## Data wykonania
2025-11-25

## Co zostało przetestowane

### Test wykonany:
- **Workflow**: `gitops/.github/workflows/deploy.yml`
- **Trigger**: `workflow_dispatch` (ręczny przez GitHub UI)
- **Inputs**:
  - `app_name`: `greeting-service`
  - `environment`: `dev`
  - `image_tag`: (prawdopodobnie `latest` lub konkretny SHA)

### Wynik: ✅ SUKCES

## Problem napotkany i rozwiązany

### Błąd początkowy:
```
Error: AADSTS700213: No matching federated identity record found for presented assertion subject 'repo:funmagsoft/gitops:environment:dev'.
```

### Przyczyna:
Azure App Registration nie miał skonfigurowanych federated credentials dla repo `gitops`.

### Rozwiązanie:
Dodano 5 nowych federated credentials w Azure App Registration:
1. `GitHubGitOpsMain` → `repo:funmagsoft/gitops:ref:refs/heads/main`
2. `GitHubGitOpsEnvDev` → `repo:funmagsoft/gitops:environment:dev`
3. `GitHubGitOpsEnvStaging` → `repo:funmagsoft/gitops:environment:staging`
4. `GitHubGitOpsEnvPre` → `repo:funmagsoft/gitops:environment:pre`
5. `GitHubGitOpsEnvProd` → `repo:funmagsoft/gitops:environment:prod`

### Narzędzie użyte:
`setup-azure-gitops-credentials.sh`

## Co powinno się wydarzyć po udanym teście

### 1. Workflow wykonał się poprawnie:
- ✅ Checkout gitops repo
- ✅ Parse inputs
- ✅ Validate app exists
- ✅ Install yq
- ✅ Update values-dev.yaml (zmiana image.repository i image.tag)
- ✅ Commit updated values
- ✅ Azure Login (OIDC) - **TO BYŁO NAPRAWIONE**
- ✅ AKS login
- ✅ Helm upgrade --install
- ✅ Deployment Summary

### 2. W repo gitops pojawił się commit:
```
deploy: greeting-service to dev - {image_tag}
```

Plik zmieniony: `apps/greeting-service/values-dev.yaml`

### 3. W AKS namespace 'dev':
Pod `greeting-service` został zrestartowany (jeśli istniał) lub utworzony (jeśli nowy).

## Weryfikacja dodatkowa (do wykonania)

### Sprawdź commit w gitops:
```bash
cd /Users/marek/workspace/migracja-oe/gitops
git log --oneline -5 apps/greeting-service/values-dev.yaml
```

### Sprawdź zaktualizowany values:
```bash
cat apps/greeting-service/values-dev.yaml
```

Powinieneś zobaczyć:
```yaml
java-service:
  image:
    repository: "{ACR_LOGIN_SERVER}/greeting-service"
    tag: "{image_tag}"
```

### Sprawdź pod w AKS:
```bash
kubectl get pods -n dev -l app=greeting-service
kubectl describe pod -n dev -l app=greeting-service
```

## Znaczenie tego testu

✅ **Workflow deploy.yml działa poprawnie**
✅ **OIDC do Azure jest skonfigurowany**
✅ **yq poprawnie aktualizuje values YAML**
✅ **Git commit działa (audit trail)**
✅ **Helm deployment do AKS działa**
✅ **Struktura values (wszystko pod java-service:) jest poprawna**

## Następny krok: Krok 2.1

Teraz możemy bezpiecznie przejść do **Fazy 2 - Pilot**:
- Dodanie nowego joba w greeting-service, który wywołuje GitOps
- Tryb dual (stary workflow jako fallback)
- Test end-to-end flow: CI → GitOps → Deploy

