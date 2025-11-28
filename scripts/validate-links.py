#!/usr/bin/env python3
"""
Script de validation des liens internes dans le livre
Valide tous les liens Markdown entre chapitres, annexes et sections
"""

import os
import re
import sys
from pathlib import Path
from typing import List, Tuple, Dict
from urllib.parse import urlparse
from collections import defaultdict

class LinkValidator:
    def __init__(self, root_dir: str = "."):
        self.root_dir = Path(root_dir)
        self.broken_links: List[Tuple[str, str, str]] = []  # (file, link, reason)
        self.valid_links: List[Tuple[str, str]] = []  # (file, link)
        self.file_cache: Dict[str, bool] = {}
        
    def find_markdown_files(self) -> List[Path]:
        """Trouve tous les fichiers Markdown dans le projet"""
        md_files = []
        for root, dirs, files in os.walk(self.root_dir):
            # Ignorer les dossiers à exclure
            dirs[:] = [d for d in dirs if d not in ['.git', 'node_modules', '.idea', '__pycache__']]
            
            for file in files:
                if file.endswith('.md'):
                    md_files.append(Path(root) / file)
        return md_files
    
    def extract_links(self, file_path: Path) -> List[str]:
        """Extrait tous les liens Markdown d'un fichier"""
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                content = f.read()
        except Exception as e:
            print(f"⚠️  Erreur lecture {file_path}: {e}")
            return []
        
        # Pattern pour les liens Markdown [texte](url)
        link_pattern = r'\[([^\]]+)\]\(([^\)]+)\)'
        links = re.findall(link_pattern, content)
        
        # Pattern pour les références [texte][ref]
        ref_pattern = r'\[([^\]]+)\]\[([^\]]+)\]'
        refs = re.findall(ref_pattern, content)
        
        # Extraire les URLs des liens
        extracted_links = [url for _, url in links]
        
        return extracted_links
    
    def resolve_link(self, source_file: Path, link: str) -> Tuple[bool, str]:
        """
        Résout un lien relatif depuis un fichier source
        Retourne (is_valid, resolved_path)
        """
        # Ignorer les liens externes (http, https, mailto)
        if link.startswith(('http://', 'https://', 'mailto:', '#')):
            return (True, link)
        
        # Ignorer les ancres seules
        if link.startswith('#'):
            return (True, link)
        
        # Résoudre le chemin relatif
        source_dir = source_file.parent
        resolved_path = (source_dir / link).resolve()
        
        # Normaliser les chemins pour comparaison
        root_normalized = self.root_dir.resolve()
        
        # Vérifier si le fichier existe
        if resolved_path.exists() and resolved_path.is_file():
            return (True, str(resolved_path))
        
        # Vérifier avec différentes variantes
        variants = [
            resolved_path.with_suffix('.md'),
            resolved_path.parent / (resolved_path.name + '.md'),
            source_dir / link,
            source_dir / (link + '.md'),
        ]
        
        for variant in variants:
            if variant.exists() and variant.is_file():
                return (True, str(variant))
        
        return (False, str(resolved_path))
    
    def validate_all_links(self) -> Dict[str, any]:
        """Valide tous les liens dans tous les fichiers Markdown"""
        md_files = self.find_markdown_files()
        stats = {
            'total_files': len(md_files),
            'total_links': 0,
            'valid_links': 0,
            'broken_links': 0,
            'external_links': 0
        }
        
        print(f"📚 Analyse de {len(md_files)} fichiers Markdown...\n")
        
        for md_file in md_files:
            relative_path = md_file.relative_to(self.root_dir)
            links = self.extract_links(md_file)
            stats['total_links'] += len(links)
            
            for link in links:
                # Compter les liens externes
                if link.startswith(('http://', 'https://', 'mailto:')):
                    stats['external_links'] += 1
                    self.valid_links.append((str(relative_path), link))
                    continue
                
                # Valider les liens internes
                is_valid, resolved = self.resolve_link(md_file, link)
                
                if is_valid:
                    stats['valid_links'] += 1
                    self.valid_links.append((str(relative_path), link))
                else:
                    stats['broken_links'] += 1
                    reason = f"Fichier non trouvé: {resolved}"
                    self.broken_links.append((str(relative_path), link, reason))
        
        return stats
    
    def print_report(self, stats: Dict[str, any]):
        """Affiche un rapport détaillé"""
        print("=" * 80)
        print("📊 RAPPORT DE VALIDATION DES LIENS")
        print("=" * 80)
        print(f"\n📁 Fichiers analysés : {stats['total_files']}")
        print(f"🔗 Liens totaux : {stats['total_links']}")
        print(f"✅ Liens valides : {stats['valid_links']}")
        print(f"❌ Liens cassés : {stats['broken_links']}")
        print(f"🌐 Liens externes : {stats['external_links']}")
        
        if self.broken_links:
            print("\n" + "=" * 80)
            print("❌ LIENS CASSÉS")
            print("=" * 80)
            for file, link, reason in self.broken_links:
                print(f"\n📄 Fichier : {file}")
                print(f"   Lien : {link}")
                print(f"   Raison : {reason}")
        
        print("\n" + "=" * 80)
        if stats['broken_links'] == 0:
            print("✅ Tous les liens sont valides !")
            return 0
        else:
            print(f"⚠️  {stats['broken_links']} lien(s) cassé(s) à corriger")
            return 1
    
    def generate_fix_suggestions(self):
        """Génère des suggestions de correction pour les liens cassés"""
        if not self.broken_links:
            return
        
        print("\n" + "=" * 80)
        print("💡 SUGGESTIONS DE CORRECTION")
        print("=" * 80)
        
        # Grouper par fichier source
        by_file = defaultdict(list)
        for file, link, reason in self.broken_links:
            by_file[file].append((link, reason))
        
        for file, links in by_file.items():
            print(f"\n📄 {file}:")
            for link, reason in links:
                # Chercher des fichiers similaires
                link_name = Path(link).stem
                suggestions = self.find_similar_files(link_name)
                if suggestions:
                    print(f"   Lien cassé: {link}")
                    print(f"   Suggestions: {', '.join(suggestions[:3])}")
    
    def find_similar_files(self, name: str) -> List[str]:
        """Trouve des fichiers avec un nom similaire"""
        similar = []
        md_files = self.find_markdown_files()
        
        name_lower = name.lower()
        for md_file in md_files:
            file_name = md_file.stem.lower()
            if name_lower in file_name or file_name in name_lower:
                similar.append(str(md_file.relative_to(self.root_dir)))
        
        return similar


def main():
    """Point d'entrée principal"""
    root_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    
    validator = LinkValidator(root_dir)
    stats = validator.validate_all_links()
    exit_code = validator.print_report(stats)
    
    if stats['broken_links'] > 0:
        validator.generate_fix_suggestions()
    
    sys.exit(exit_code)


if __name__ == "__main__":
    main()

