# Validation des liens internes

## Audit et correction des liens entre chapitres et annexes

Ce document liste les liens internes du livre et leur statut de validation.

> ⚠️ **Note** : Les liens doivent être vérifiés régulièrement pour maintenir la cohérence du livre.

---

## Liens dans le README.md

### Chapitres principaux

| Lien | Destination | Statut | Notes |
|------|-------------|-------|-------|
| `preface.md` | Préface | ✅ Valide | - |
| `partie-i-fondations-techniques/chapitre-1-introduction-scala-monde-bancaire.md` | Chapitre 1 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-i-fondations-techniques/chapitre-2-concepts-base-architecture-bancaire.md` | Chapitre 2 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-ii-conception-coeur-systeme/chapitre-3-design-noyau-fonctionnel.md` | Chapitre 3 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-ii-conception-coeur-systeme/chapitre-4-services-communications.md` | Chapitre 4 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-iii-moteurs-critiques/chapitre-5-moteur-ordres.md` | Chapitre 5 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-iii-moteurs-critiques/chapitre-6-calcul-risque.md` | Chapitre 6 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-iii-moteurs-critiques/chapitre-7-ledger-reglement.md` | Chapitre 7 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-iv-infrastructure-exploitation/chapitre-8-deploiement-exploitation.md` | Chapitre 8 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-iv-infrastructure-exploitation/chapitre-9-observabilite-supervision.md` | Chapitre 9 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-v-securite-conformite/chapitre-10-securite-bancaire.md` | Chapitre 10 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-v-securite-conformite/chapitre-11-conformite-audit.md` | Chapitre 11 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-vi-performance-scalabilite/chapitre-12-performance-tuning.md` | Chapitre 12 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-vi-performance-scalabilite/chapitre-13-resilience-tests.md` | Chapitre 13 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-vii-extensions-innovation/chapitre-14-open-banking-apis.md` | Chapitre 14 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-vii-extensions-innovation/chapitre-15-machine-learning-analytique.md` | Chapitre 15 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-viii-etudes-cas-avenir/chapitre-16-etudes-cas.md` | Chapitre 16 | ⚠️ À vérifier | Structure avec sous-dossiers |
| `partie-viii-etudes-cas-avenir/chapitre-17-perspectives.md` | Chapitre 17 | ⚠️ À vérifier | Structure avec sous-dossiers |

### Annexes

| Lien | Destination | Statut | Notes |
|------|-------------|-------|-------|
| `annexes/annexe-a-configuration-sbt-docker.md` | Annexe A | ✅ Valide | - |
| `annexes/annexe-b-schemas-kafka.md` | Annexe B | ✅ Valide | - |
| `annexes/annexe-c-templates-kubernetes.md` | Annexe C | ✅ Valide | - |
| `annexes/annexe-d-correspondance-librairies.md` | Annexe D | ✅ Valide | - |
| `annexes/annexe-e-lexique-financier.md` | Annexe E | ✅ Valide | - |
| `annexes/annexe-f-exemples-code-scala.md` | Annexe F | ✅ Valide | - |
| `annexes/annexe-g-monitoring-observabilite.md` | Annexe G | ✅ Valide | - |
| `annexes/annexe-h-migration-java-scala.md` | Annexe H | ✅ Valide | - |
| `annexes/annexe-i-standards-reglementations.md` | Annexe I | ✅ Valide | - |
| `annexes/annexe-j-glossaire-technique.md` | Annexe J | ✅ Valide | - |
| `annexes/annexe-k-guide-tests.md` | Annexe K | ✅ Valide | - |
| `annexes/annexe-l-patterns-architecture.md` | Annexe L | ✅ Valide | - |
| `annexes/annexe-m-troubleshooting.md` | Annexe M | ✅ Valide | - |
| `annexes/annexe-n-bibliographie-ressources.md` | Annexe N | ✅ Valide | - |
| `annexes/annexe-o-pipelines-cicd.md` | Annexe O | ✅ Valide | - |
| `annexes/annexe-p-securite-avancee.md` | Annexe P | ✅ Valide | - |
| `annexes/annexe-q-optimisation-jvm.md` | Annexe Q | ✅ Valide | - |
| `annexes/annexe-r-modeles-donnees.md` | Annexe R | ✅ Valide | - |
| `annexes/annexe-s-disaster-recovery.md` | Annexe S | ✅ Valide | - |
| `annexes/annexe-t-index-complet.md` | Annexe T | ✅ Valide | - |
| `annexes/annexe-u-exercices-pratiques.md` | Annexe U | ✅ Valide | Nouveau |

---

## Problèmes identifiés

### 1. Structure des chapitres

**Problème** : Les chapitres sont organisés en sous-dossiers (ex: `chapitre-1/1-1-...md`) mais les liens dans le README pointent vers des fichiers `.md` à la racine des parties.

**Solution recommandée** :
- Option A : Créer des fichiers index pour chaque chapitre qui pointent vers les sous-sections
- Option B : Aplatir la structure et créer des fichiers uniques par chapitre
- Option C : Mettre à jour les liens pour pointer vers les premières sections

### 2. Duplication chapitres 16-17

**Problème** : Des fichiers existent dans `partie-vii-extensions-innovation/chapitre-16` et `chapitre-17` qui ne devraient pas être numérotés comme chapitres.

**Solution** : Ces fichiers devraient être :
- Intégrés dans les chapitres 14-15 existants
- Déplacés vers des annexes
- Renommés pour éviter la confusion

---

## Script de validation (à créer)

```bash
#!/bin/bash
# Script de validation des liens Markdown

echo "Validation des liens internes..."

# Trouver tous les fichiers .md
find . -name "*.md" -type f | while read file; do
    echo "Vérification de $file"
    
    # Extraire tous les liens markdown
    grep -oP '\[.*?\]\(.*?\)' "$file" | while read link; do
        # Extraire l'URL du lien
        url=$(echo "$link" | grep -oP '\(.*?\)' | tr -d '()')
        
        # Vérifier si c'est un lien interne
        if [[ $url == *.md ]]; then
            # Vérifier si le fichier existe
            if [[ ! -f "$url" ]]; then
                echo "  ❌ Lien cassé: $link dans $file"
            else
                echo "  ✅ Lien valide: $link"
            fi
        fi
    done
done
```

---

## Recommandations

1. **Créer des fichiers index** pour chaque chapitre qui servent de point d'entrée
2. **Valider régulièrement** les liens avec un script automatisé
3. **Documenter les conventions** de nommage des fichiers
4. **Utiliser des liens relatifs** plutôt qu'absolus pour faciliter la portabilité

---

## Checklist de validation

- [ ] Tous les liens du README.md sont valides
- [ ] Tous les liens entre chapitres sont valides
- [ ] Tous les liens vers les annexes sont valides
- [ ] Les références croisées dans le texte sont correctes
- [ ] Les liens dans l'index (Annexe T) sont à jour
- [ ] Script de validation créé et fonctionnel

---

**Dernière mise à jour** : À compléter après validation complète

