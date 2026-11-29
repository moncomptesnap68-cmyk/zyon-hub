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
