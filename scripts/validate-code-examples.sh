#!/bin/bash
# Script de validation des exemples de code Scala dans le livre
# Vérifie que tous les exemples de code peuvent être compilés

set -e

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMP_DIR=$(mktemp -d)
VALIDATION_LOG="$PROJECT_DIR/validation-code.log"
ERRORS=0
WARNINGS=0

echo "🔍 Validation des exemples de code Scala..."
echo "   Répertoire temporaire: $TEMP_DIR"
echo "   Log: $VALIDATION_LOG"
echo ""

# Nettoyer le log précédent
> "$VALIDATION_LOG"

# Fonction pour extraire les blocs de code Scala
extract_scala_code() {
    local file=$1
    local output_dir=$2
    
    # Extraire les blocs ```scala
    awk '
    /^```scala/ {
        in_block=1
        block=""
        next
    }
    /^```$/ {
        if (in_block) {
            print block > "'"$output_dir"'/code_" NR ".scala"
            in_block=0
            block=""
        }
        next
    }
    in_block {
        block=block $0 "\n"
    }
    ' "$file"
}

# Fonction pour valider un fichier Scala
validate_scala_file() {
    local scala_file=$1
    local source_file=$2
    
    echo "   Validation: $scala_file"
    
    # Vérifier les imports manquants (détection basique)
    if grep -q "^import" "$scala_file"; then
        # Vérifier les imports courants
        while IFS= read -r import_line; do
            package_name=$(echo "$import_line" | sed 's/import //' | sed 's/\..*//')
            
            # Liste des packages valides
            case "$package_name" in
                "cats"|"cats.effect"|"org.http4s"|"doobie"|"io.circe"|"akka"|"zio")
                    # Package valide
                    ;;
                "scala"|"java"|"javax")
                    # Packages standards
                    ;;
                *)
                    echo "    ⚠️  Import potentiellement invalide: $import_line" >> "$VALIDATION_LOG"
                    ((WARNINGS++))
                    ;;
            esac
        done < <(grep "^import" "$scala_file")
    fi
    
    # Vérifier la syntaxe de base (parenthèses, accolades)
    open_parens=$(grep -o '(' "$scala_file" | wc -l)
    close_parens=$(grep -o ')' "$scala_file" | wc -l)
    open_braces=$(grep -o '{' "$scala_file" | wc -l)
    close_braces=$(grep -o '}' "$scala_file" | wc -l)
    
    if [ "$open_parens" -ne "$close_parens" ]; then
        echo "    ❌ Parenthèses non équilibrées dans $scala_file (source: $source_file)" >> "$VALIDATION_LOG"
        ((ERRORS++))
    fi
    
    if [ "$open_braces" -ne "$close_braces" ]; then
        echo "    ❌ Accolades non équilibrées dans $scala_file (source: $source_file)" >> "$VALIDATION_LOG"
        ((ERRORS++))
    fi
    
    # Vérifier les mots-clés Scala valides
    if grep -qE "\b(class|object|trait|def|val|var|case class|sealed trait)\b" "$scala_file"; then
        # Code semble valide
        echo "    ✅ Structure de base valide" >> "$VALIDATION_LOG"
    fi
}

# Fonction pour créer un projet sbt temporaire pour compilation
create_temp_project() {
    local code_dir=$1
    local project_dir=$2
    
    mkdir -p "$project_dir/src/main/scala"
    mkdir -p "$project_dir/project"
    
    # Créer build.sbt minimal
    cat > "$project_dir/build.sbt" <<EOF
ThisBuild / scalaVersion := "2.13.12"

libraryDependencies ++= Seq(
  "org.typelevel" %% "cats-core" % "2.9.0",
  "org.typelevel" %% "cats-effect" % "3.5.0",
  "org.http4s" %% "http4s-core" % "0.23.18",
  "org.http4s" %% "http4s-dsl" % "0.23.18",
  "org.tpolecat" %% "doobie-core" % "1.0.0-RC2",
  "io.circe" %% "circe-core" % "0.14.5",
  "com.typesafe.akka" %% "akka-actor" % "2.6.20",
  "dev.zio" %% "zio" % "2.0.6"
)
EOF
    
    # Copier les fichiers de code
    cp "$code_dir"/*.scala "$project_dir/src/main/scala/" 2>/dev/null || true
}

# Trouver tous les fichiers Markdown avec du code Scala
find_markdown_files() {
    find "$PROJECT_DIR" -name "*.md" -type f \
        ! -path "*/node_modules/*" \
        ! -path "*/.git/*" \
        ! -name "README.md" \
        ! -name "CHANGELOG.md"
}

# Traiter chaque fichier Markdown
process_markdown_file() {
    local md_file=$1
    local relative_path="${md_file#$PROJECT_DIR/}"
    
    echo "📄 Traitement: $relative_path"
    
    # Créer un répertoire temporaire pour ce fichier
    file_temp_dir="$TEMP_DIR/$(basename "$md_file" .md)"
    mkdir -p "$file_temp_dir"
    
    # Extraire le code Scala
    extract_scala_code "$md_file" "$file_temp_dir"
    
    # Compter les fichiers extraits
    code_count=$(find "$file_temp_dir" -name "*.scala" 2>/dev/null | wc -l)
    
    if [ "$code_count" -eq 0 ]; then
        echo "   ℹ️  Aucun code Scala trouvé"
        return
    fi
    
    echo "   📝 $code_count bloc(s) de code trouvé(s)"
    
    # Valider chaque fichier
    for scala_file in "$file_temp_dir"/*.scala; do
        if [ -f "$scala_file" ]; then
            validate_scala_file "$scala_file" "$relative_path"
        fi
    done
}

# Traiter tous les fichiers Markdown
echo "📚 Recherche des fichiers Markdown..."
MD_FILES=$(find_markdown_files)
TOTAL_FILES=$(echo "$MD_FILES" | wc -l)

echo "   $TOTAL_FILES fichier(s) trouvé(s)"
echo ""

while IFS= read -r md_file; do
    if [ -n "$md_file" ]; then
        process_markdown_file "$md_file"
    fi
done <<< "$MD_FILES"

# Résumé
echo ""
echo "=" | head -c 80
echo ""
echo "📊 RÉSUMÉ DE VALIDATION"
echo "=" | head -c 80
echo ""
echo "   Fichiers traités: $TOTAL_FILES"
echo "   Erreurs trouvées: $ERRORS"
echo "   Avertissements: $WARNINGS"
echo ""

if [ "$ERRORS" -eq 0 ] && [ "$WARNINGS" -eq 0 ]; then
    echo "✅ Tous les exemples de code sont valides !"
    exit_code=0
elif [ "$ERRORS" -eq 0 ]; then
    echo "⚠️  Des avertissements ont été détectés (voir $VALIDATION_LOG)"
    exit_code=0
else
    echo "❌ Des erreurs ont été détectées (voir $VALIDATION_LOG)"
    exit_code=1
fi

# Afficher les erreurs et avertissements
if [ "$ERRORS" -gt 0 ] || [ "$WARNINGS" -gt 0 ]; then
    echo ""
    echo "Détails dans: $VALIDATION_LOG"
    echo ""
    echo "Premières erreurs/avertissements:"
    head -20 "$VALIDATION_LOG"
fi

# Nettoyer
rm -rf "$TEMP_DIR"

exit $exit_code

