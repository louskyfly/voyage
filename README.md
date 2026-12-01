# Voyage · OpenChamber

Lis tes discussions OpenChamber **hors-ligne** sur iPad, et prépare les prompts à envoyer en rentrant.

## Le principe

1. **Sur le PC, avant de partir** : lance `Partir` (dans `tools/`). Il interroge OpenChamber en local et écrit `snapshot.json` dans `OneDrive/Voyage`.
2. **Sur l'iPad** : ouvre l'application, touche **Importer**, choisis `snapshot.json`. Tu peux lire les dernières discussions et écrire un prompt par discussion. Tout est stocké sur l'iPad ; le PC peut être éteint.
3. **Au retour** : dans **Mes prompts**, touche **Exporter** (ou **Partager…**), enregistre `prompts-voyage-….json` dans `OneDrive/Voyage`. Sur le PC, lance `Rentrer` : chaque prompt est mis en file d'attente dans la bonne discussion.

## Installation sur l'iPad

1. Ouvre <https://louskyfly.github.io/voyage/> dans Safari.
2. Partager → **Sur l'écran d'accueil**.
3. Ouvre l'icône **Voyage** une première fois avec internet pour que le cache hors-ligne se remplisse.

## Fichiers PC

- `tools/Partir.cmd` : crée l'instantané des discussions récentes.
- `tools/Rentrer.cmd` : lit le dernier `prompts-voyage-*.json` et met les prompts en file d'attente via l'API locale d'OpenChamber.
- `tools/voyage-partir.ps1` et `tools/voyage-rentrer.ps1` : les scripts eux-mêmes.

Options utiles :

```powershell
# Plus de discussions / plus de messages
.\tools\voyage-partir.ps1 -Limit 20 -MessagesPerSession 120

# Vérifier ce que Rentrer ferait, sans rien envoyer
.\tools\voyage-rentrer.ps1 -DryRun
```

## Vie privée

L'application est un simple site statique : elle n'envoie rien sur Internet. Les conversations importées et les prompts restent dans le stockage local du navigateur de l'iPad. Aucune donnée n'est publiée dans ce dépôt.

## Développement

Aucune dépendance, aucun build. Servir le dossier avec n'importe quel serveur statique :

```powershell
python -m http.server 8768
```

Puis ouvrir `http://127.0.0.1:8768/`.

Pour tester avec un instantané sans passer par le sélecteur de fichiers :

```
http://127.0.0.1:8768/?load=./snapshot.json
```

Après une modification des fichiers, incrémenter `CACHE` dans `sw.js` pour forcer la mise à jour du cache hors-ligne.
