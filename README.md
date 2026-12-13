# Speaker Alerts (Alertes haut-parleurs)

Mod Factorio **2.1** — fenêtre **compacte** listant **tous** les haut-parleurs programmables avec **Afficher l’alerte**, qu’ils soient en alerte ou non. Pensé pour **200–300** entrées.

## Ligne (dense)

1. Cercle **rouge** = en alerte, **vert** = inactive  
2. Icône d’alerte  
3. Message / nom  
4. Stock circuit, ex. `alarme à 240000 gaz de houille — 80%`  
5. Bouton **Aller**

Surface / heure / âge : dans l’infobulle de la ligne.

La fenêtre est **épinglable** (pas via `player.opened`) : ouvrir une alerte vanilla, la carte ou une entité ne la ferme pas. Fermeture via **X** ou le raccourci.

## Installation

Copiez le dossier `speaker-alerts` dans `~/Library/Application Support/factorio/mods` (macOS), activez le mod, rechargez.

## Stock %

`% = current / threshold × 100` où `threshold` est la constante de la condition circuit du haut-parleur, et `current` la somme du signal sur les fils rouge + vert (`get_circuit_network` + `get_signal`).

## Limites

- Le registre stocke les **LuaEntity** (pas `get_entity_by_unit_number` : le prototype `programmable-speaker` n’a pas le flag `get-by-unit-number`).
- Pas de virtualisation native GUI Factorio : réutilisation des lignes + skip si rien n’a changé.  
- Pas de fil = pas de valeur courante (seuil seul ou « — »).  
- Comparaison signal/signal : valeurs affichées, sans %.
- Les haut-parleurs avec « Afficher l’alerte » apparaissent même si la condition circuit est fausse.
