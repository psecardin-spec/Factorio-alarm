# Speaker Alerts (Alertes haut-parleurs)

Mod Factorio **2.0** qui ouvre une fenêtre listant les **alertes actives** des **haut-parleurs programmables** (programmable speakers). Compatible avec les packs Pyanodon typiques (pas de dépendance Py).

## Installation

1. Copiez le dossier `speaker-alerts` dans le répertoire `mods` de Factorio  
   **ou** zippez le dossier en `speaker-alerts_0.1.0.zip` (le zip doit contenir un dossier racine `speaker-alerts` avec `info.json` à l’intérieur).
2. Emplacements habituels du dossier `mods` :
   - Windows : `%APPDATA%\Factorio\mods`
   - Linux : `~/.factorio/mods`
   - macOS : `~/Library/Application Support/factorio/mods`
3. Activez **Speaker Alerts** dans le gestionnaire de mods, puis rechargez / démarrez la partie.

## Utilisation

- **Raccourci clavier** (par défaut) : `Ctrl + Maj + A`  
  Modifiable dans Options → Contrôles → Mods → Speaker Alerts.
- **Barre de raccourcis** : bouton « Alertes haut-parleurs » (icône du haut-parleur).
- La fenêtre liste : message, surface, position, heure de jeu (création), âge, bouton **Aller**.
- **Aller** centre la vue carte (contrôleur distant 2.0) sur l’alerte.
- La liste se rafraîchit automatiquement tant que la fenêtre est ouverte (et via le bouton Actualiser).
- `Échap` ferme la fenêtre.

## Configuration en jeu (importante)

Sur chaque haut-parleur programmable :

1. Branchez la condition circuit / logistique qui doit déclencher l’alarme.
2. Cochez **Afficher l’alerte** (`Show alert`) — sans cela, rien n’apparaît dans cette fenêtre.
3. Renseignez le **message** et l’**icône** d’alerte si besoin.
4. Vérifiez que les alertes personnalisées ne sont pas désactivées / mises en sourdine dans les options d’alertes du joueur.

## Limites

- Uniquement les alertes de type **custom** liées aux **programmable speakers** (pas trains, dégâts, robots, etc.).
- Liste **par joueur** (ce que voit `get_alerts` pour vous).
- Pas d’événement moteur « alerte déclenchée » : actualisation périodique pendant que l’UI est ouverte.
- Les haut-parleurs en lecture seule (son sans alerte) n’apparaissent pas.

## Fichiers

| Fichier | Rôle |
| --- | --- |
| `info.json` | Métadonnées, `factorio_version: "2.0"` |
| `data.lua` | Raccourci clavier + shortcut barre |
| `control.lua` | Collecte des alertes + GUI |
| `locale/fr` / `locale/en` | Textes FR (prioritaire selon langue) + EN |
