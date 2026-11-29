# ZYON — guide GitHub pour mises à jour clients

## Principe

Tu n'es pas obligé de passer par GitHub, mais c'est le plus simple pour avoir une URL fixe.

Le lien `raw.githubusercontent.com` pointe toujours vers le dernier fichier poussé sur la branche `main`. Quand tu fais `git push`, le fichier change à la même URL. Tes clients n'ont pas besoin d'un nouveau lien : ils relancent le loader et reçoivent la version à jour.

Important : un script déjà lancé dans Roblox ne se met pas à jour tout seul. La mise à jour est reçue au prochain run du loader.

Le dépôt doit être public. Un dépôt privé demande un token, ce que la plupart des executeurs n'envoient pas.

---

## Étape 1 — créer le dépôt

1. Va sur https://github.com/new
2. `Repository name` : `zyon-hub`
3. Laisse `Public` coché.
4. Ne coche pas `Add a README file`, ni `.gitignore`, ni licence. Le dépôt doit être vide.
5. Clique `Create repository`.

Tu obtiendras une URL du genre :

```text
https://github.com/<TON_USER>/zyon-hub.git
```

Remplace `<TON_USER>` par ton vrai pseudo GitHub partout dans ce guide.

---

## Étape 2 — installer Git

1. Télécharge Git : https://git-scm.com/download/win
2. Installe avec les options par défaut.
3. Ferme et rouvre PowerShell.

Vérifie :

```powershell
git --version
```

Si une version s'affiche, c'est bon.

---

## Étape 3 — ouvrir le bon dossier

Les fichiers sont déjà prêts ici :

```text
C:\Users\wass\Documents\jb\ZYON_GITHUB\
```

Dans PowerShell :

```powershell
cd C:\Users\wass\Documents\jb\ZYON_GITHUB
```

Tu dois voir :

```text
loader.lua
PUSH.md
ZYON_HUB_V3_EN.lua
```

Vérifie avec :

```powershell
dir
```

---

## Étape 4 — pousser les fichiers

Copie-colle ces commandes une par une :

```powershell
git init
git config user.name "<TON_PSEUDO>"
git config user.email "<TON_MAIL>"
git remote add origin https://github.com/<TON_USER>/zyon-hub.git
git add ZYON_HUB_V3_EN.lua loader.lua
git commit -m "ZYON V3.8 English"
git branch -M main
git push -u origin main
```

Si GitHub demande une fenêtre de connexion, connecte-toi avec ton compte.

Si tu vois `fatal: remote origin already exists`, remplace la ligne `git remote add origin ...` par :

```powershell
git remote set-url origin https://github.com/<TON_USER>/zyon-hub.git
```

Si tu as coché `Add a README` par erreur, fais avant le push :

```powershell
git pull origin main --allow-unrelated-histories
```

---

## Étape 5 — récupérer le lien raw

Sur GitHub, ouvre `ZYON_HUB_V3_EN.lua`, clique `Raw`, copie l'URL.

Elle doit ressembler à :

```text
https://raw.githubusercontent.com/<TON_USER>/zyon-hub/main/ZYON_HUB_V3_EN.lua
```

C'est cette URL qui reste fixe pour toujours.

---

## Étape 6 — loader à donner aux clients

Ne donne pas le fichier de 9027 lignes. Donne seulement cette ligne, remplace `<TON_USER>` :

```lua
local u="https://raw.githubusercontent.com/<TON_USER>/zyon-hub/main/ZYON_HUB_V3_EN.lua?cb="..os.time();local s;local ok,b=pcall(game.HttpGet,game,u);if ok then s=b else local r=request or (syn and syn.request);if r then local x=r({Url=u,Method="GET"});s=type(x)=="table" and x.Body or x end end;assert(s and #s>200000,"fetch failed");loadstring(s)()
```

Le `?cb=` avec `os.time()` force GitHub à resservir le fichier frais au lieu d'une version en cache.

Après exécution : `TEST` → `UNLOCK` → `RightShift`, ou badge `Z` sur mobile.

---

## Étape 7 — publier une mise à jour

Modifie `ZYON_HUB_V3_EN.lua`, puis dans le même dossier :

```powershell
git add ZYON_HUB_V3_EN.lua
git commit -m "update ZYON"
git push
```

Les clients relancent le loader. Aucun nouveau lien.

Si tu modifies aussi le loader :

```powershell
git add loader.lua ZYON_HUB_V3_EN.lua
git commit -m "update loader and hub"
git push
```

---

## Dépannage

| Message | Cause | Correctif |
|---|---|---|
| `404: Not Found` | mauvais pseudo, repo ou branche | vérifie l'URL raw exacte |
| `fetch failed` | fichier vide ou mauvais lien | confirme que `ZYON_HUB_V3_EN.lua` est bien sur `main` |
| `200 lignes max` | le client a collé le gros fichier | donne seulement la ligne loader |
| ancienne version | cache GitHub | le `?cb=` est déjà dans la ligne ; sinon attends 1-2 min |
| `remote origin already exists` | remote déjà configuré | `git remote set-url origin ...` |
| dépôt privé | raw demande auth | passe le dépôt en `Public` |

---

## Vérification finale

Teste ta ligne raw dans un navigateur. Tu dois voir le début du script avec :

```text
-- ZYON-BUILD: 2026-11-19.1 | 19/11/2026
```

Si ce texte apparaît, le lien est bon.
