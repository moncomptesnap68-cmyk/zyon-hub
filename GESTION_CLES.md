# ZYON : licences centralisées

Tableau administrateur privé : https://zyon-licenses-admin.speedycider2.chatgpt.site

Connexion avec le compte ChatGPT propriétaire. Les utilisateurs du script n'ont pas accès au tableau.

## Utilisateurs

Distribuer désormais cette commande :

```lua
loadstring(game:HttpGet("https://zyon-licenses-api.speedycider2.chatgpt.site/loader.lua"))()
```

Le chargeur exige un exécuteur capable de requêtes HTTPS POST. Aucune clé permanente de test ni aucun secret administrateur n'est distribué. La clé est conservée localement dans `zyon_managed_key.txt` ; chaque lancement la revalide côté serveur.

Les utilisateurs de l'ancien chargeur doivent adopter cette commande une première fois. Le fichier obfusqué et l'ancien chargeur ne sont pas remplacés automatiquement, pour éviter une migration silencieuse qui bloquerait leurs anciennes licences.

## Gestion

- Créer de 1 à 100 clés ; durée en jours, 0 = permanente.
- Commencer la durée à la création ou à la première activation.
- Les clés complètes sont affichées une seule fois. Copier/télécharger immédiatement.
- Suspendre, réactiver, révoquer, bannir une clé ou un appareil, supprimer une clé.
- Prolonger une clé et réinitialiser sa liaison appareil.
- Débannir un appareil depuis son onglet ; les clés bannies restent bannies.
- Historique des 1 000 dernières actions, export CSV et recherche.

La suspension ne met pas l'horloge d'expiration en pause. Les expirations et validations utilisent l'heure du serveur. L'identifiant d'appareil est fourni par le client : il limite le partage ordinaire mais ne constitue pas une attestation matérielle inviolable.

## Versions

Dans « Versions & mises à jour », télécharger le script préparé, le modifier, puis le publier avec un numéro de version et des notes. Le script doit conserver le marqueur `ZYON-MANAGED: 1` et l'intégration du chargeur. Il est stocké dans le stockage privé du service ; son code désobfusqué n'est pas ajouté à ce dépôt public.

Publier uniquement des scripts dont la provenance et le fonctionnement ont été vérifiés. Le panneau vérifie la taille et les marqueurs, pas la compilation Luau. Le chargeur compile avant d'arrêter l'ancien hub, puis tente un retour à la dernière source en mémoire si le démarrage échoue. Un retour ne garantit pas l'annulation des effets déjà produits par du code en échec.

Les clients en cours interrogent le serveur toutes les 30 secondes. Révocation ou bannissement : arrêt au prochain contrôle. Trois échecs réseau consécutifs entraînent aussi l'arrêt (environ 90 secondes, hors durée des requêtes). Le rechargement réinitialise potentiellement l'état du menu. Une version précédente peut être réactivée dans le tableau.

Une modification GitHub du fichier principal ne publie pas automatiquement une version : publication explicite via le tableau. Cela évite de distribuer un commit intermédiaire aux utilisateurs. Le chargeur garde la même URL.

## Architecture et exploitation

Deux Sites : API publique et panneau privé. Le panneau vérifie l'identité fournie par la plateforme et refuse les écritures d'une autre origine. Il appelle l'API avec un secret de liaison stocké exclusivement dans les variables d'environnement de production des deux Sites (`ADMIN_TOKEN`). Ne jamais mettre ce secret dans Lua, le navigateur ou GitHub.

Stockage R2 : clés et identifiants d'appareil hachés SHA-256, écritures conditionnelles ETag avec reprise sur conflit pour éviter la perte d'une activation concurrente. Les versions Lua sont immuables par empreinte. Stockage central adapté à un petit service (limite applicative : 5 000 clés ; pas une architecture haut débit). La limitation de requêtes est locale à chaque instance et ne remplace pas une protection globale contre les abus.

Un script exécuté sur un appareil client peut être modifié ou copié par ce client. Ce service ne rend pas un code Roblox inviolable et ne révoque pas d'anciennes copies autonomes déjà distribuées.

L'ancien fichier `_deploy/worker.b64` contient un secret administrateur en clair. Il reste dans l'historique GitHub même après suppression. Retirer ou renouveler ce secret sur l'ancien hébergement ; le nouveau service ne l'utilise pas. Les anciennes clés ne sont pas importées automatiquement.

## Validation

```sh
cd license-service
npm test
```

Tests : autorisation administrateur, hachage, activation concurrente, expiration, statuts, prolongation, liaison appareil, bannissement, suppression, publication et retour de version. Tests HTTP effectués sur le service déployé : activation, téléchargement exact, refus après révocation, suppression de la clé de contrôle. Fonctionnement en jeu à valider dans Roblox.


## Protection de distribution v2

Même URL publique du chargeur ; relancer une fois les anciens clients pour utiliser le protocole v2. Les clés existantes sont conservées. Le point `/v1/script` ne distribue plus le code et répond 410.

Le téléchargement exige un jeton HMAC signé par le serveur, lié à la licence, à son identifiant d'appareil et à la version. Il expire après 60 secondes et ne peut être consommé qu'une fois ; sa consommation est atomique via R2. Changer le statut d'une clé ou réinitialiser son appareil invalide aussi ses jetons en attente. Limite persistante : 12 téléchargements par licence en 10 minutes ; les contrôles de validité ordinaires ne comptent pas dans cette limite.

Le code est analysé, minifié avec renommage des identifiants locaux puis encodé dans une enveloppe Lua. Les noms globaux, membres, chaînes et parenthèses sémantiques sont conservés. Les affectations Luau simples sont normalisées ; une nouvelle publication avec une syntaxe non prise en charge est refusée. Le code distribué contient une empreinte pseudonyme de la licence. Les paquets sont accompagnés d'un SHA-256 que le chargeur vérifie lorsque l'exécuteur fournit une fonction de hachage compatible. Les secrets serveur n'entrent jamais dans le chargeur.

L'encodage n'est pas un chiffrement à secret : le décodeur doit être présent chez le client. Un utilisateur autorisé déterminé peut encore récupérer le code décodé ou retirer les contrôles côté client. Le filigrane peut être retiré et n'est pas une preuve d'attribution. Les copies déjà obtenues ne peuvent pas être effacées à distance.

Les paquets utilisent bit32 et loadstring. Syntaxe Lua et contrôles HTTP testés ; compatibilité et comportement complets à valider dans Roblox avant diffusion commerciale. Dépendances vendoriées : luaparse 0.3.1 et luamin 1.0.4 (MIT), avec adaptations pour conserver les parenthèses et les regroupements arithmétiques. Licences dans `license-service/api/THIRD_PARTY_LICENSES.txt`.

## Correction du tableau administrateur

Le serveur du tableau utilise `redirect: 'manual'` : `redirect: 'error'` provoquait une exception dans le runtime Cloudflare sans le drapeau de compatibilité correspondant, avant même l'appel à l'API. Les redirections sont refusées explicitement sans retransmettre le secret vers une autre adresse. Les corps POST sont tamponnés en JSON et les erreurs réseau, authentification, réponse non JSON et redirection reçoivent des codes distincts.

Accès du tableau limité au propriétaire dans la politique Sites et par une vérification serveur de l'adresse signée, configurée dans le secret `OWNER_EMAIL`. Les clients continuent d'utiliser uniquement l'API publique de validation. Les contrôles internes de diagnostic exigent le secret serveur et l'accès privé de la plateforme ; ils ne sont pas ouverts aux visiteurs.

Interface : état de connexion visible, bouton de vérification, durées prédéfinies, compte propriétaire affiché, menus d'actions par licence et messages d'erreur détaillés. Pas de nouvelle tentative automatique sur une création pour éviter des clés doublonnées.
