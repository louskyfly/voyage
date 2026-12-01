# Voyage · OpenChamber

Lis tes discussions OpenChamber **hors-ligne** sur iPad, et prépare les prompts à envoyer en rentrant.

## Le principe (cloud)

1. **Sur le PC** : une synchronisation automatique met à jour l'instantané dans un dépôt GitHub **privé** (`louskyfly/voyage-data`) toutes les 2 minutes, tant que le PC est allumé.
2. **Sur l'iPad** : ouvre Voyage. L'instantané se récupère tout seul, puis se rafraîchit régulièrement. Lis, puis écris un prompt par discussion.
3. **Au retour** : dans **Mes prompts**, touche **Publier**. Le PC récupère les prompts tout seul (toutes les 2 minutes) et les met en file d'attente. `Rentrer` reste disponible pour forcer.

Aucun fichier à déplacer, et rien à lancer avant de partir. Le PC peut être éteint pendant le voyage.

## Installation sur l'iPad

1. Ouvre <https://louskyfly.github.io/voyage/> dans Safari.
2. Partager → **Sur l'écran d'accueil**.
3. Ouvre l'icône **Voyage** une première fois avec internet pour que le cache hors-ligne se remplisse.

## Activer le cloud (une seule fois)

1. Sur le PC, le dépôt privé `louskyfly/voyage-data` existe déjà et `Partir` y pousse l'instantané.
2. Sur l'iPad, touche l'icône **nuage** dans Voyage.
3. Crée un jeton GitHub **fine-grained** : <https://github.com/settings/personal-access-tokens/new>
   - Repository access : **Only select repositories** → `voyage-data`
   - Permissions → Repository permissions → **Contents : Read and write**
4. Colle le jeton dans l'app, puis **Enregistrer**. Le jeton reste sur l'iPad, limité à ce dépôt privé.

## Sans cloud (fichier)

L'app garde le mode fichier en secours :

1. `Partir` écrit aussi `snapshot.json` dans `OneDrive/Voyage`.
2. Sur l'iPad : **Importer** → choisis `snapshot.json`.
3. Au retour : **Exporter** → enregistre `prompts-voyage-….json` dans `OneDrive/Voyage`.
4. Sur le PC : `Rentrer`.

## Synchronisation automatique

La tâche Windows **Voyage Sync** lance `tools/voyage-sync.ps1` toutes les 2 minutes tant que la session Windows est ouverte :

- elle vérifie qu'OpenChamber répond ;
- elle reconstruit l'instantané ;
- elle ne pousse dans le dépôt privé que si le contenu a changé (pas de commit inutile) ;
- si OpenChamber est fermé ou le PC éteint, elle ne fait rien.

Sur l'iPad, l'app récupère l'instantané à l'ouverture, au retour au premier plan, et toutes les minutes. `Partir` reste disponible pour forcer une mise à jour immédiate.

La tâche Windows **Voyage Pull** fait l'inverse toutes les 2 minutes : elle récupère `prompts.json` du dépôt privé et met les prompts en file d'attente dans OpenChamber. `Rentrer` reste disponible pour forcer.

Les deux tâches tournent tant que la session Windows est ouverte ; elles ne font rien si OpenChamber est fermé ou le PC éteint.

## Fichiers PC

- `tools/Partir.cmd` : force une mise à jour immédiate de l'instantané.
- `tools/Rentrer.cmd` : récupère `prompts.json` du dépôt (ou le fichier OneDrive) et met les prompts en file d'attente via l'API locale d'OpenChamber.
- `tools/voyage-partir.ps1`, `tools/voyage-rentrer.ps1` et `tools/voyage-sync.ps1` : les scripts.

Options utiles :

```powershell
.\tools\voyage-partir.ps1 -Limit 20 -MessagesPerSession 120
.\tools\voyage-partir.ps1 -NoCloud          # fichier OneDrive seulement
.\tools\voyage-rentrer.ps1 -DryRun          # vérifier sans rien envoyer
```

## Vie privée

L'application est un site statique : elle n'envoie rien d'autre que les appels GitHub nécessaires. Les conversations sont stockées dans le dépôt **privé** `voyage-data` et dans le stockage local de l'iPad. Le dépôt public `voyage` ne contient que le code.

## Développement

Aucune dépendance, aucun build. Servir le dossier avec n'importe quel serveur statique :

```powershell
python -m http.server 8768
```

Puis ouvrir `http://127.0.0.1:8768/`.

Après une modification des fichiers, incrémenter `CACHE` dans `sw.js` pour forcer la mise à jour du cache hors-ligne.
