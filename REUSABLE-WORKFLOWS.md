# Reusable Workflows - Przewodnik

Kompletny przewodnik dotyczący używania reusable workflows w GitHub Actions, ze szczególnym uwzględnieniem mechanizmu secrets, variables i inputs.

---

## 📚 Podstawowe zasady

### Hierarchia i dziedziczenie

| Typ | Dziedziczenie | Przekazywanie | Gdzie definiować |
|-----|---------------|---------------|------------------|
| **Secrets** | ❌ NIE | ✅ Explicite przez `secrets:` | Calling repo |
| **Variables** | ✅ TAK | ✅ Automatyczne z calling repo | Calling repo |
| **Inputs** | ❌ NIE | ✅ Explicite przez `with:` | Calling workflow |
| **Outputs** | ❌ NIE | ✅ Zwracane przez `outputs:` | Reusable workflow |
| **GitHub context** | ✅ TAK | ✅ Automatyczne | Z calling repo |

---

## 🔐 Secrets

### Zasada
**Secrets MUSZĄ być przekazane explicite** z calling workflow do reusable workflow.

### Definicja w reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
on:
  workflow_call:
    secrets:
      AZURE_CLIENT_ID:
        required: true
      AZURE_TENANT_ID:
        required: true
      AZURE_SUBSCRIPTION_ID:
        required: true
```

### Użycie w calling workflow

```yaml
# greeting-service/.github/workflows/cicd.yml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    secrets:
      AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
      AZURE_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
      AZURE_SUBSCRIPTION_ID: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

### Gdzie definiować wartości

**W calling repo** (`greeting-service`):
- Settings → Secrets and variables → Actions → Repository secrets

```
AZURE_CLIENT_ID          = abc-123-def
AZURE_TENANT_ID          = tenant-456
AZURE_SUBSCRIPTION_ID    = sub-789
GITOPS_PAT               = ghp_xxxxxxxxxxxxx
```

**W reusable workflow repo** (`github-actions-templates`):
- ❌ **NICZEGO nie definiujesz** - reusable workflow nie ma własnych secrets

### Użycie w reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
jobs:
  build:
    steps:
      - name: Azure Login (OIDC)
        uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

---

## 📊 Variables

### Zasada
**Variables są automatycznie dziedziczone** z calling repo. NIE trzeba ich przekazywać explicite.

### Użycie w reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
env:
  APP_NAME: ${{ inputs.app_name }}
  ACR_NAME: ${{ vars.ACR_NAME }}                    # ⭐ Z calling repo!
  ACR_LOGIN_SERVER: ${{ vars.ACR_LOGIN_SERVER }}    # ⭐ Z calling repo!

jobs:
  build:
    steps:
      - name: Login to ACR
        run: az acr login --name ${ACR_NAME}
      
      - name: Tag images
        run: |
          docker tag ${APP_NAME}:${GITHUB_SHA::7} ${ACR_LOGIN_SERVER}/${APP_NAME}:${GITHUB_SHA::7}
```

### Gdzie definiować wartości

**W calling repo** (`greeting-service`):
- Settings → Secrets and variables → Actions → Repository variables

```
ACR_NAME                 = hycomcminternal
ACR_LOGIN_SERVER         = hycomcminternal.azurecr.io
```

**W reusable workflow repo** (`github-actions-templates`):
- ❌ **NICZEGO nie definiujesz** - variables są brane z calling repo

### ⚠️ Uwaga

Jeśli w reusable workflow używasz `${{ vars.ACR_NAME }}`, to wartość jest pobierana z **calling repo** (np. `greeting-service`), **NIE** z repo reusable workflow (`github-actions-templates`).

To może być nieoczywiste, ale jest to zamierzone zachowanie GitHub Actions!

---

## 📥 Inputs

### Zasada
**Inputs są przekazywane explicite** przez calling workflow za pomocą `with:`.

### Definicja w reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
on:
  workflow_call:
    inputs:
      app_name:
        type: string
        required: true
        description: "Name of the application (e.g., greeting-service)"
      environment:
        type: string
        required: false
        default: "dev"
        description: "Target environment"
```

### Przekazywanie z calling workflow

```yaml
# greeting-service/.github/workflows/cicd.yml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: greeting-service
      environment: dev
```

### Użycie w reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
env:
  APP_NAME: ${{ inputs.app_name }}

jobs:
  build:
    steps:
      - name: Build
        run: echo "Building ${{ inputs.app_name }}"
```

---

## 📤 Outputs

### Zasada
**Outputs są zwracane** z reusable workflow do calling workflow.

### Definicja w reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
on:
  workflow_call:
    outputs:
      image_tag:
        description: "Short SHA of the built image"
        value: ${{ jobs.build.outputs.image_tag }}

jobs:
  build:
    outputs:
      image_tag: ${{ steps.set_sha.outputs.short_sha }}
    
    steps:
      - name: Set SHORT_SHA
        id: set_sha
        run: echo "short_sha=${GITHUB_SHA::7}" >> $GITHUB_OUTPUT
```

### Użycie w calling workflow

```yaml
# greeting-service/.github/workflows/cicd.yml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: greeting-service

  deploy-to-dev:
    needs: build
    runs-on: ubuntu-latest
    steps:
      - name: Use output from build
        run: |
          echo "Image tag: ${{ needs.build.outputs.image_tag }}"
```

---

## 🌍 GitHub Context

### Zasada
**Kontekst GitHub jest dziedziczony** z calling workflow.

### Przykłady

```yaml
# W reusable workflow (build.yml):
steps:
  - name: Check context
    run: |
      echo "Event: ${{ github.event_name }}"        # push/pull_request z calling repo
      echo "SHA: ${{ github.sha }}"                 # SHA z calling repo
      echo "Repo: ${{ github.repository }}"         # greeting-service (calling repo!)
      echo "Branch: ${{ github.ref }}"              # Branch z calling repo
```

**Rezultat** (gdy wywołane z `greeting-service`):
```
Event: push
SHA: abc1234567890...
Repo: funmagsoft/greeting-service
Branch: refs/heads/main
```

### Warunki if

```yaml
# build.yml
- name: Build Docker image for PR (no push)
  if: ${{ github.event_name == 'pull_request' }}    # ⭐ Event z calling repo
  run: docker build -t ${APP_NAME}:${GITHUB_SHA::7}-pr .

- name: Build Docker image
  if: ${{ github.event_name == 'push' }}            # ⭐ Event z calling repo
  run: docker build -t ${APP_NAME}:${GITHUB_SHA::7} .
```

**Zachowanie**:
- Jeśli w `greeting-service` robisz **push** → `github.event_name == 'push'` → buduje i pushuje
- Jeśli w `greeting-service` robisz **PR** → `github.event_name == 'pull_request'` → tylko build

---

## 🎯 Przykład kompletny

### Struktura repozytoriów

```
funmagsoft/
├── github-actions-templates/          # Reusable workflows
│   └── .github/workflows/
│       └── build.yml                  # Reusable workflow
│
├── greeting-service/                  # Calling repo
│   └── .github/workflows/
│       └── cicd.yml                   # Calling workflow
│
└── hello-service/                     # Calling repo
    └── .github/workflows/
        └── cicd.yml                   # Calling workflow
```

### 1. Reusable workflow

```yaml
# github-actions-templates/.github/workflows/build.yml
name: Build Java Service (CI only)

on:
  workflow_call:
    inputs:
      app_name:
        type: string
        required: true
    outputs:
      image_tag:
        description: "Short SHA of the built image"
        value: ${{ jobs.build.outputs.image_tag }}
    secrets:
      AZURE_CLIENT_ID:
        required: true
      AZURE_TENANT_ID:
        required: true
      AZURE_SUBSCRIPTION_ID:
        required: true

permissions:
  id-token: write
  contents: read

env:
  APP_NAME: ${{ inputs.app_name }}
  ACR_NAME: ${{ vars.ACR_NAME }}                    # ⭐ Z calling repo
  ACR_LOGIN_SERVER: ${{ vars.ACR_LOGIN_SERVER }}    # ⭐ Z calling repo

jobs:
  build:
    runs-on: ubuntu-latest
    outputs:
      image_tag: ${{ steps.set_sha.outputs.short_sha }}

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Build Maven
        run: mvn -B verify

      - name: Set SHORT_SHA
        id: set_sha
        run: echo "short_sha=${GITHUB_SHA::7}" >> $GITHUB_OUTPUT

      - name: Build Docker image
        if: ${{ github.event_name == 'push' }}    # ⭐ Event z calling repo
        run: docker build -t ${APP_NAME}:${GITHUB_SHA::7} .

      - name: Azure Login (OIDC)
        if: ${{ github.event_name == 'push' }}
        uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      - name: Login to ACR
        if: ${{ github.event_name == 'push' }}
        run: az acr login --name ${ACR_NAME}

      - name: Push to ACR
        if: ${{ github.event_name == 'push' }}
        run: |
          docker tag ${APP_NAME}:${GITHUB_SHA::7} ${ACR_LOGIN_SERVER}/${APP_NAME}:${GITHUB_SHA::7}
          docker push ${ACR_LOGIN_SERVER}/${APP_NAME}:${GITHUB_SHA::7}
```

### 2. Calling workflow (greeting-service)

```yaml
# greeting-service/.github/workflows/cicd.yml
name: CI/CD

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

permissions:
  id-token: write
  contents: read

jobs:
  build:
    name: "Build (CI)"
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    
    with:
      app_name: greeting-service    # ⭐ Input explicite
    
    secrets:
      AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}           # ⭐ Secret explicite
      AZURE_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
      AZURE_SUBSCRIPTION_ID: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

  deploy-to-dev:
    name: "Deploy to Dev (GitOps)"
    needs: build
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    
    steps:
      - name: Trigger GitOps deployment
        uses: peter-evans/repository-dispatch@v3
        with:
          token: ${{ secrets.GITOPS_PAT }}
          repository: funmagsoft/gitops
          event-type: deploy
          client-payload: |
            {
              "app_name": "greeting-service",
              "environment": "dev",
              "image_tag": "${{ needs.build.outputs.image_tag }}",    # ⭐ Output z build
              "acr_server": "${{ vars.ACR_LOGIN_SERVER }}"            # ⭐ Variable z greeting-service
            }
```

### 3. Konfiguracja secrets/variables

**greeting-service → Settings → Secrets and variables → Actions**

**Repository secrets**:
```
AZURE_CLIENT_ID          = abc-123-def-456
AZURE_TENANT_ID          = tenant-789-xyz
AZURE_SUBSCRIPTION_ID    = sub-111-222-333
GITOPS_PAT               = ghp_abcdefghijklmnop123456
```

**Repository variables**:
```
ACR_NAME                 = hycomcminternal
ACR_LOGIN_SERVER         = hycomcminternal.azurecr.io
```

**hello-service → Settings → Secrets and variables → Actions**

**Repository secrets**: (te same nazwy, mogą być inne wartości)
```
AZURE_CLIENT_ID          = xyz-999-abc-888
AZURE_TENANT_ID          = tenant-789-xyz
AZURE_SUBSCRIPTION_ID    = sub-111-222-333
GITOPS_PAT               = ghp_abcdefghijklmnop123456
```

**Repository variables**: (te same nazwy, te same wartości jeśli używają tego samego ACR)
```
ACR_NAME                 = hycomcminternal
ACR_LOGIN_SERVER         = hycomcminternal.azurecr.io
```

---

## 🔄 Przepływ danych

```
┌─────────────────────────────────────────────-─────────────────────┐
│ greeting-service (calling repo)                                   │
│                                                                   │
│  Push to main                                                     │
│    ↓                                                              │
│  .github/workflows/cicd.yml                                       │
│    ↓                                                              │
│  Job: build                                                       │
│    uses: github-actions-templates/build.yml                       │
│    with:                                                          │
│      app_name: greeting-service          ← Input explicite        │
│    secrets:                                                       │
│      AZURE_CLIENT_ID: ${{ secrets.* }}   ← Secret z greeting-...  │
│    (implicit)                                                     │
│      vars.ACR_NAME                       ← Variable z greeting-.. │
│      github.event_name = "push"          ← Context z greeting-... │
└───────────────────────────────────────-───────────────────────────┘
                              ↓
┌──────────────────────────────────────────────────────-────────────┐
│ github-actions-templates (reusable workflow repo)                 │
│                                                                   │
│  .github/workflows/build.yml                                      │
│    ↓                                                              │
│  Job: build                                                       │
│    env:                                                           │
│      APP_NAME: ${{ inputs.app_name }}    ← "greeting-service"     │
│      ACR_NAME: ${{ vars.ACR_NAME }}      ← Z greeting-service!    │
│    steps:                                                         │
│      - Azure Login                                                │
│        client-id: ${{ secrets.AZURE_CLIENT_ID }}                  │
│      - Build Docker                                               │
│        if: github.event_name == 'push'   ← Z greeting-service!    │
│      - Push to ACR                                                │
│        ${ACR_LOGIN_SERVER}               ← Z greeting-service!    │
│    outputs:                                                       │
│      image_tag: abc1234                  ← Zwracany do cicd.yml   │
└────────────────────────────────────────────────────────────────-──┘
                              ↓
┌───────────────────────────────────────────────-───────────────────┐
│ greeting-service (calling repo)                                   │
│                                                                   │
│  Job: deploy-to-dev                                               │
│    needs: build                                                   │
│    steps:                                                         │
│      - repository_dispatch                                        │
│        image_tag: ${{ needs.build.outputs.image_tag }} ← "abc1234"│
│        acr_server: ${{ vars.ACR_LOGIN_SERVER }}                   │
└───────────────────────────────────────────────────────-───────────┘
```

---

## 📋 Checklist: Dodawanie nowego serwisu

### Krok 1: Repo serwisu (np. payment-service)

**Settings → Secrets and variables → Actions**

**Secrets** (dodaj):

- [ ] `AZURE_CLIENT_ID`
- [ ] `AZURE_TENANT_ID`
- [ ] `AZURE_SUBSCRIPTION_ID`
- [ ] `GITOPS_PAT`

**Variables** (dodaj):

- [ ] `ACR_NAME`
- [ ] `ACR_LOGIN_SERVER`

### Krok 2: Workflow serwisu

```yaml
# payment-service/.github/workflows/cicd.yml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: payment-service    # ⭐ Zmień nazwę
    secrets:
      AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
      AZURE_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
      AZURE_SUBSCRIPTION_ID: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

### Krok 3: Reusable workflow

❌ **NICZEGO nie zmieniaj!** Reusable workflow działa dla wszystkich serwisów.

---

## ⚠️ Typowe błędy

### 1. Próba użycia secrets bez przekazania

**❌ ŹLE**:

```yaml
# calling workflow (greeting-service/cicd.yml)
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: greeting-service
    # Brak sekcji secrets!
```

**Rezultat**: `Error: Required secret 'AZURE_CLIENT_ID' not provided`

**✅ DOBRZE**:

```yaml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: greeting-service
    secrets:
      AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
      # ...
```

### 2. Definiowanie secrets/variables w reusable workflow repo

**❌ ŹLE**:

- Dodajesz `ACR_NAME` do Settings w repo `github-actions-templates`

**Rezultat**: Variable nie będzie używana! Variables są brane z calling repo.

**✅ DOBRZE**:

- Dodaj `ACR_NAME` do Settings w każdym repo serwisu (`greeting-service`, `hello-service`, etc.)

### 3. Zapomnienie o przekazaniu input

**❌ ŹLE**:

```yaml
# calling workflow
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    # Brak 'with: app_name'
```

**Rezultat**: `Error: Required input 'app_name' not provided`

**✅ DOBRZE**:

```yaml
jobs:
  build:
    uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
    with:
      app_name: greeting-service
```

---

## 🎓 Best Practices

### 1. Używaj konkretnych wersji reusable workflow

**❌ Unikaj**:

```yaml
uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@main
```

**✅ Lepiej** (dla produkcji):

```yaml
uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@v1.0.0
# lub
uses: funmagsoft/github-actions-templates/.github/workflows/build.yml@abc1234
```

**Zaleta**: Stabilność, nie zepsują się workflows po zmianie w `main`.

### 2. Dokumentuj wymagane secrets/variables

W reusable workflow dodaj komentarz lub dokumentację:

```yaml
# build.yml
on:
  workflow_call:
    secrets:
      AZURE_CLIENT_ID:
        required: true
        # Uwaga: Calling repo musi mieć ten secret zdefiniowany
```

### 3. Używaj sensownych nazw dla inputs

**❌ ŹLE**:

```yaml
inputs:
  name:    # Za ogólne
    type: string
```

**✅ DOBRZE**:

```yaml
inputs:
  app_name:    # Jasne i konkretne
    type: string
```

### 4. Zawsze definiuj outputs jeśli potrzebujesz wyników

```yaml
on:
  workflow_call:
    outputs:
      image_tag:
        description: "Short SHA of the built image"
        value: ${{ jobs.build.outputs.image_tag }}
```

---

## 📚 Dokumentacja GitHub

- [Reusable workflows](https://docs.github.com/en/actions/using-workflows/reusing-workflows)
- [Workflow syntax](https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions)
- [Contexts](https://docs.github.com/en/actions/learn-github-actions/contexts)
- [Encrypted secrets](https://docs.github.com/en/actions/security-guides/encrypted-secrets)
- [Variables](https://docs.github.com/en/actions/learn-github-actions/variables)

---

**Autor**: AI Assistant  
**Data**: 2025-11-26  
**Wersja**: 1.0

