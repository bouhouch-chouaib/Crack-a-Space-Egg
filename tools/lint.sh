#!/usr/bin/env bash
# Vérifie le code avec selene (règles : selene.toml, std = roblox). Lancé par le hook pre-push (tools/hooks).
# Cherche selene : dans le PATH, sinon via Aftman installé sur H: (AFTMAN_HOME=H:/Jeux_Roblox/aftman).
# Sortie 1 s'il y a des erreurs, 2 si selene est introuvable.
cd "$(dirname "$0")/.." || exit 2

if ! command -v selene >/dev/null 2>&1; then
	export AFTMAN_HOME="${AFTMAN_HOME:-H:/Jeux_Roblox/aftman}"
	for s in "$AFTMAN_HOME/.aftman/bin/selene.exe" "$HOME/.aftman/bin/selene.exe"; do
		if [ -x "$s" ]; then
			d="$(dirname "$s")"
			command -v cygpath >/dev/null 2>&1 && d="$(cygpath -u "$d")"
			PATH="$d:$PATH"
			break
		fi
	done
fi
if ! command -v selene >/dev/null 2>&1; then
	echo "selene introuvable : installer les outils avec Aftman (voir CLAUDE.md)." >&2
	exit 2
fi

selene "${@:-src}"
