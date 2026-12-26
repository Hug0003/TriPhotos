# Tri Photos

App iPhone pour trier sa galerie d'un geste : **à gauche, supprimer ; à droite, garder**.

- Trie toute la galerie ou un seul mois, photos et vidéos.
- Rien n'est supprimé pendant le tri : tu revois la corbeille, puis iOS demande une confirmation.
- Le tri reprend où tu l'as laissé.
- Aucun serveur, aucun compte : tes photos ne quittent pas ton iPhone.

Les éléments supprimés restent 30 jours dans « Supprimés récemment ». L'espace est libéré ensuite, ou dès que tu vides cet album. Avec Photos iCloud, la suppression touche tous tes appareils.

## Installer depuis Windows

Il faut un iPhone sous iOS 17 ou plus récent, un câble USB et un identifiant Apple gratuit.

1. Sur le PC, installe iTunes et iCloud **en version web**, pas depuis le Microsoft Store. Les liens sont sur [sideloadly.io](https://sideloadly.io/).
2. Installe Sideloadly depuis ce même site.
3. Télécharge `TriPhotos.ipa` depuis la dernière version, dans **Releases**.
4. Branche l'iPhone, déverrouille-le et touche **Se fier à cet ordinateur**.
5. Dans Sideloadly, choisis ton iPhone, ajoute `TriPhotos.ipa`, entre ton identifiant Apple, puis clique sur **Start**. Sideloadly est un logiciel tiers : un identifiant Apple secondaire est préférable.
6. Sur l'iPhone, ouvre **Réglages > Général > VPN et gestion de l'appareil**, choisis ton identifiant et fais confiance à l'app.
7. Active **Réglages > Confidentialité et sécurité > Mode développeur**, puis redémarre l'iPhone.
8. Ouvre Tri Photos et choisis **Autoriser l'accès complet**.

Pour un premier essai, supprime seulement 2 ou 3 photos sans importance et vérifie qu'elles sont dans « Supprimés récemment ».

## Chaque semaine

Avec un identifiant Apple gratuit, l'app expire après 7 jours. Active le renouvellement automatique dans Sideloadly, ou refais les étapes 4 et 5. **Ne supprime pas l'app avant** : tu perdrais ton tri en cours, mais pas tes photos.

## Développement

Le projet Xcode est créé par [XcodeGen](https://github.com/yonaskolb/XcodeGen) à partir de `project.yml`. Chaque envoi sur `main` lance les tests sur un iPhone simulé, puis publie `TriPhotos.ipa` si tout passe.
