#!/bin/bash
set -e

# Azure App Registration ID (Service Principal)
APP_ID="7b8b9347-3536-4fa5-84b8-9272c069d174"

echo "🔧 Dodawanie federated credentials dla gitops repo do Azure App Registration"
echo "App ID: $APP_ID"
echo ""

# 1. Main branch
echo "1/5: Dodawanie credential dla main branch..."
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters '{
    "name": "GitHubGitOpsMain",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:ref:refs/heads/main",
    "description": "GitHub Actions OIDC for gitops repo main branch",
    "audiences": ["api://AzureADTokenExchange"]
  }' || echo "⚠️  Credential już istnieje lub błąd - kontynuuję..."

# 2. Environment: dev
echo "2/5: Dodawanie credential dla environment dev..."
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters '{
    "name": "GitHubGitOpsEnvDev",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:dev",
    "description": "GitHub Actions OIDC for gitops repo environment dev",
    "audiences": ["api://AzureADTokenExchange"]
  }' || echo "⚠️  Credential już istnieje lub błąd - kontynuuję..."

# 3. Environment: staging
echo "3/5: Dodawanie credential dla environment staging..."
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters '{
    "name": "GitHubGitOpsEnvStaging",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:staging",
    "description": "GitHub Actions OIDC for gitops repo environment staging",
    "audiences": ["api://AzureADTokenExchange"]
  }' || echo "⚠️  Credential już istnieje lub błąd - kontynuuję..."

# 4. Environment: pre
echo "4/5: Dodawanie credential dla environment pre..."
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters '{
    "name": "GitHubGitOpsEnvPre",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:pre",
    "description": "GitHub Actions OIDC for gitops repo environment pre",
    "audiences": ["api://AzureADTokenExchange"]
  }' || echo "⚠️  Credential już istnieje lub błąd - kontynuuję..."

# 5. Environment: prod
echo "5/5: Dodawanie credential dla environment prod..."
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters '{
    "name": "GitHubGitOpsEnvProd",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:funmagsoft/gitops:environment:prod",
    "description": "GitHub Actions OIDC for gitops repo environment prod",
    "audiences": ["api://AzureADTokenExchange"]
  }' || echo "⚠️  Credential już istnieje lub błąd - kontynuuję..."

echo ""
echo "✅ Zakończono! Weryfikacja:"
echo ""
az ad app federated-credential list --id "$APP_ID" --output table

echo ""
echo "📝 Powinno być 9 credentials total (4 stare + 5 nowych dla gitops)"

