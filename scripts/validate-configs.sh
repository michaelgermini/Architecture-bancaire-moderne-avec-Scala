#!/bin/bash
# Script de validation des configurations (application.conf, docker-compose.yml, etc.)

set -e

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ERRORS=0
WARNINGS=0

echo "🔍 Validation des fichiers de configuration..."
echo ""

# Fonction pour valider un fichier HOCON (application.conf)
validate_hocon() {
    local file=$1
    
    if [ ! -f "$file" ]; then
        return
    fi
    
    echo "   Validation HOCON: $file"
    
    # Vérifier la syntaxe de base (accolades équilibrées)
    open_braces=$(grep -o '{' "$file" | wc -l)
    close_braces=$(grep -o '}' "$file" | wc -l)
    
    if [ "$open_braces" -ne "$close_braces" ]; then
        echo "    ❌ Accolades non équilibrées dans $file"
        ((ERRORS++))
        return
    fi
    
    # Vérifier les valeurs critiques
    if grep -q "password.*=" "$file" && ! grep -q "password.*=.*\${" "$file"; then
        echo "    ⚠️  Mot de passe en clair détecté dans $file"
        ((WARNINGS++))
    fi
    
    echo "    ✅ Syntaxe HOCON valide"
}

# Fonction pour valider docker-compose.yml
validate_docker_compose() {
    local file=$1
    
    if [ ! -f "$file" ]; then
        return
    fi
    
    echo "   Validation Docker Compose: $file"
    
    # Vérifier que docker-compose peut parser le fichier
    if command -v docker-compose &> /dev/null; then
        if docker-compose -f "$file" config > /dev/null 2>&1; then
            echo "    ✅ Configuration Docker Compose valide"
        else
            echo "    ❌ Erreur dans la configuration Docker Compose"
            ((ERRORS++))
        fi
    else
        echo "    ⚠️  docker-compose non installé, validation ignorée"
        ((WARNINGS++))
    fi
}

# Fonction pour valider les fichiers YAML (Kubernetes)
validate_yaml() {
    local file=$1
    
    if [ ! -f "$file" ]; then
        return
    fi
    
    echo "   Validation YAML: $file"
    
    # Vérifier l'indentation de base (pas de tabs)
    if grep -q $'\t' "$file"; then
        echo "    ⚠️  Tabs détectés dans $file (utilisez des espaces)"
        ((WARNINGS++))
    fi
    
    # Vérifier les accolades/indentation
    if command -v yamllint &> /dev/null; then
        if yamllint "$file" > /dev/null 2>&1; then
            echo "    ✅ Syntaxe YAML valide"
        else
            echo "    ⚠️  Problèmes YAML détectés (yamllint)"
            ((WARNINGS++))
        fi
    else
        echo "    ℹ️  yamllint non installé, validation basique uniquement"
    fi
}

# Fonction pour valider les scripts shell
validate_shell_script() {
    local file=$1
    
    if [ ! -f "$file" ]; then
        return
    fi
    
    echo "   Validation Shell: $file"
    
    # Vérifier avec shellcheck si disponible
    if command -v shellcheck &> /dev/null; then
        if shellcheck "$file" > /dev/null 2>&1; then
            echo "    ✅ Script shell valide"
        else
            echo "    ⚠️  Problèmes détectés par shellcheck dans $file"
            shellcheck "$file" || true
            ((WARNINGS++))
        fi
    else
        # Vérification basique avec bash -n
        if bash -n "$file" 2>/dev/null; then
            echo "    ✅ Syntaxe shell valide"
        else
            echo "    ❌ Erreur de syntaxe dans $file"
            bash -n "$file" || true
            ((ERRORS++))
        fi
    fi
}

# Valider tous les fichiers de configuration
echo "📋 Validation des configurations..."

# Application.conf
find "$PROJECT_DIR" -name "application.conf" -type f | while read -r file; do
    validate_hocon "$file"
done

# Docker Compose
find "$PROJECT_DIR" -name "docker-compose.yml" -o -name "docker-compose.yaml" | while read -r file; do
    validate_docker_compose "$file"
done

# YAML (Kubernetes)
find "$PROJECT_DIR" -path "*/k8s/*" -name "*.yaml" -o -path "*/k8s/*" -name "*.yml" | while read -r file; do
    validate_yaml "$file"
done

# Scripts shell
find "$PROJECT_DIR/scripts" -name "*.sh" -type f | while read -r file; do
    validate_shell_script "$file"
done

# Résumé
echo ""
echo "=" | head -c 80
echo ""
echo "📊 RÉSUMÉ"
echo "=" | head -c 80
echo ""
echo "   Erreurs: $ERRORS"
echo "   Avertissements: $WARNINGS"
echo ""

if [ "$ERRORS" -eq 0 ]; then
    echo "✅ Toutes les configurations sont valides !"
    exit 0
else
    echo "❌ Des erreurs ont été détectées"
    exit 1
fi

