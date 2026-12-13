# Speaker Alerts (Alertes haut-parleurs)

Mod Factorio **2.1** qui ouvre une fenêtre listant **tous** les **haut-parleurs programmables** configurés comme source d’alerte (`Afficher l’alerte`), qu’ils soient **en alerte** ou **inactifs**. Compatible avec les packs Pyanodon typiques (pas de dépendance Py).

## Installation

1. Copiez le dossier `speaker-alerts` dans le répertoire `mods` de Factorio  
   **ou** zippez le dossier en `speaker-alerts_0.2.0.zip` (le zip doit contenir un dossier racine `speaker-alerts` avec `info.json` à l’intérieur).
2. Emplacements habituels du dossier `mods` :
   - Windows : `%APPDATA%\Factorio\mods`
   - Linux : `~/.factorio/mods`
   - macOS : `~/Library/Application Support/factorio/mods`
3. Activez **Speaker Alerts** dans le gestionnaire de mods, puis rechargez / démarrez la partie.

## Utilisation

- **Raccourci clavier** (par défaut) : `Ctrl + Maj + A`  
  Modifiable dans Options → Contrôles → Mods → Speaker Alerts.
- **Barre de raccourcis** : bouton « Alertes haut-parleurs » (icône du haut-parleur).
- La fenêtre liste : **état** (En alerte / Inactive), message, surface, position, heure / âge (si en alerte), bouton **Aller**.
- **Aller** centre la vue carte (contrôleur distant) sur le haut-parleur.
- La liste se rafraîchit automatiquement tant que la fenêtre est ouverte (et via le bouton Actualiser).
- `Échap` ferme la fenêtre.

## Configuration en jeu (importante)

Sur chaque haut-parleur programmable :

1. Branchez la condition circuit / logistique qui doit déclencher l’alarme.
2. Cochez **Afficher l’alerte** (`Show alert`) — sans cela, le haut-parleur n’apparaît pas dans cette fenêtre.
3. Renseignez le **message** et l’**icône** d’alerte si besoin.
4. Vérifiez que les alertes personnalisées ne sont pas désactivées / mises en sourdine dans les options d’alertes du joueur.

## Limites

- Uniquement les entités de type **programmable-speaker** avec `alert_parameters.show_alert = true`.
- L’état « En alerte » suit ce que voit `get_alerts` pour **votre** joueur (options d’alertes personnelles).
- Les haut-parleurs sans « Afficher l’alerte » (son seul) n’apparaissent pas.
- Le registre des haut-parleurs est mis à jour à la construction / destruction / collage de réglages ; un scan complet est fait au chargement.

## Fichiers

| Fichier | Rôle |
| --- | --- |
| `info.json` | Métadonnées, `factorio_version: "2.1"` |
| `data.lua` | Raccourci clavier + shortcut barre |
| `control.lua` | Registre des haut-parleurs + GUI |
| `locale/fr` / `locale/en` | Textes FR + EN |
