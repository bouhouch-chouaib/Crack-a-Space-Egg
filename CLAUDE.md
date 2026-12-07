# Consignes pour Claude Code

Deux personnes travaillent sur ce jeu en même temps, chacune avec son propre Claude Code, sur **la même place Roblox** (Team Create) et **le même dépôt Git**. Ces règles évitent que les deux Claude s'écrasent mutuellement. Lire aussi le [README](README.md) (méthode de travail, organisation, règles de code).

## Outils

- **Ropilot** (MCP `Ropilot`) : lecture et écriture des scripts, commandes Lua en édition, tests en Play. Dans Studio, le plugin Ropilot doit être sur **Connect**. Vérifier la place connectée avec `ropilot_studio_connection` : ce doit être « Crack the Asteroid » (87721638618474).
- **MCP officiel Roblox Studio** (MCP `Roblox_Studio`) : clics, touches, défilement dans l'interface pendant un Play, captures d'écran.
- Pas de Rojo : le plugin Rojo ne doit jamais être connecté (il réécrirait les scripts de Studio).

## Studio est la source de vérité

- Le code et l'art vivent dans la place. `src/` n'est qu'une **copie exportée** pour l'historique Git.
- Toute modification se fait dans Studio (voir la méthode du README). Une modif faite seulement dans `src/` sera écrasée au prochain export.

## Travailler à deux sur la même place

- **Chacun sa zone.** Avant de toucher un système, demander à l'utilisateur si l'autre personne y travaille. Les fichiers partagés par tout le jeu (`Shared.Config`, `GameService`, `DataService`, `Main`, `Remotes`) : prévenir avant de les modifier, et n'y faire que des changements courts.
- **Jamais deux Claude sur le même script ou le même modèle en même temps.** Dans Team Create, la dernière écriture gagne. Relire un script juste avant de le modifier (`ropilot_sourcecontrol_requestscript`), pas une version lue une heure plus tôt.
- **Constructions dans `Workspace`** (vaisseau, bases, décors) : seulement dans la zone de l'utilisateur, et jamais de reconstruction complète d'un modèle partagé (`Workspace.Ship`) sans accord.
- **Tests en Play** : chaque Play est local à son Studio, les deux personnes peuvent tester en même temps. Ne pas réinitialiser les données de sauvegarde (`ropilot_resetdata`) sans demander : elles sont partagées.
- **Publication** de la version jouable : jamais par Claude, c'est l'utilisateur qui publie.

## Git

Les deux personnes poussent sur `main`, sans branches. À chaque fin de tâche :

1. `git pull --rebase` pour récupérer le travail de l'autre.
2. Exporter depuis Studio (redemander les scripts modifiés à Ropilot, puis `bash tools/export-scripts.sh`) et vérifier avec `bash tools/lint.sh` (selene sur `src`).
3. Commit court et précis (ce qui a changé, pour le joueur), puis `git push`.

- Conflit dans `src/` : ne pas le résoudre à la main. Annuler (`git rebase --abort`), refaire le pull, ré-exporter depuis Studio : Studio a toujours raison.
- Conflit dans `docs/` ou `tools/` (fichiers écrits à la main) : le résoudre normalement en gardant les deux apports.
- Jamais de `git push --force` sur `main`.
- L'export recopie tous les scripts de la place, y compris ceux de l'autre personne. C'est normal : les deux Studio partagent le même code.

## Selene avant chaque push (une fois par PC)

Le hook `tools/hooks/pre-push` lance selene sur `src/` et bloque le push s'il y a des erreurs. Installation :

1. Outils du dépôt (`aftman.toml`) avec Aftman, par exemple sur H: : `AFTMAN_HOME=H:/Jeux_Roblox/aftman aftman install` (`tools/lint.sh` cherche selene dans le PATH, puis dans `H:/Jeux_Roblox/aftman`, puis dans `~/.aftman`).
2. Activer le hook dans la copie du dépôt : `git config core.hooksPath tools/hooks`.

## Ajouter Ropilot à Claude Code (une fois par PC)

Ropilot s'installe comme extension de l'onglet **Chat** de Claude Desktop, que l'onglet **Code** ne voit pas. Ajouter dans `~/.claude.json`, sous `mcpServers` (chemins à adapter au PC) :

```json
"Ropilot": {
  "type": "stdio",
  "command": "C:\\Users\\<utilisateur>\\AppData\\Roaming\\ropilot\\bin\\ropilot-infra-helper.exe",
  "args": ["mcp", "--ropilot-external-mcp"],
  "env": { "ROPILOT_USERDATA": "C:\\Users\\<utilisateur>\\AppData\\Roaming\\ropilot" }
},
"Roblox_Studio": {
  "type": "stdio",
  "command": "cmd.exe",
  "args": ["/c", "cd /d %LOCALAPPDATA%\\Roblox && .\\mcp.bat"]
}
```

Puis redémarrer la session Claude Code.
