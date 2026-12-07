# Mise en ligne de l'application SCEA Guidal – Suivi Récoltes

Durée : environ 20 minutes. Rien à installer sur l'ordinateur.

Contenu du dossier :

| Fichier | Rôle |
|---|---|
| `app/` | L'application publiée sur GitHub Pages (page, logo, réglages) |
| `.github/workflows/pages.yml` | La publication automatique sur GitHub Pages |
| `app/config.js` | Le seul fichier à modifier : adresse et clé Supabase |
| `supabase/schema-complet.sql` | La base de données complète, pour une **nouvelle** installation |
| `supabase/maj-0N-….sql` | Les mises à jour, pour une base **déjà** installée |

---

## Étape 1 — Créer le projet Supabase

1. Allez sur https://supabase.com et créez un compte gratuit (**Start your project**).
2. Cliquez sur **New project**.
   - Nom : `scea-guidal`
   - Mot de passe de la base : générez-le et **gardez-le en lieu sûr**
   - Région : **Paris (eu-west-3)** ou une région Europe
3. Attendez 1 à 2 minutes que le projet soit prêt.

## Étape 2 — Créer la base de données

1. Dans le menu de gauche : **SQL Editor** → **New query**.
2. Ouvrez le fichier `supabase/schema-complet.sql` avec le Bloc-notes, copiez **tout** le contenu et collez-le.
3. Cliquez sur **Run**. Le message attendu est *Success. No rows returned*.

Cela crée en une fois toute la base à jour : tables (saisonniers, 17 produits, récoltes, horaires, colis de l'équipe, stock de fin de mois, tarifs, SMIC, comptes, journal), contrôles et droits d'accès. Les fichiers `maj-…` ne servent pas pour une nouvelle installation.

## Étape 3 — Régler la connexion

Menu **Authentication** → **Sign In / Providers** (ou **Providers** → **Email**) :

- **Enable Email provider** : activé
- **Allow new users to sign up** : activé (sert à la création des comptes depuis l'app). Depuis `maj-06`, la base refuse toute inscription qui n'a pas été préparée depuis l'onglet **Équipe** dans les 15 minutes précédentes.
- **Confirm email** : **désactivé**. Les identifiants ne sont pas de vraies adresses e-mail, aucune confirmation ne peut donc être reçue.

Cliquez sur **Save**.

## Étape 4 — Créer votre compte responsable

1. Menu **Authentication** → **Users** → **Add user** → **Create new user**.
2. E-mail : `admin@scea-guidal.app`
3. Mot de passe : celui de votre choix (6 caractères minimum).
4. Cochez **Auto Confirm User**, puis **Create user**.

Vous vous connecterez avec l'identifiant **admin** et ce mot de passe. Vous pourrez ensuite changer votre nom affiché et votre identifiant dans l'onglet **Équipe** de l'application.

## Étape 5 — Brancher l'application sur Supabase

1. Dans Supabase : **Project Settings** → **API** (ou le bouton **Connect** en haut).
2. Copiez **Project URL** (ex. `https://abcdxyz.supabase.co`) et la clé **anon public** (longue suite de caractères commençant par `eyJ`, ou `sb_publishable_…`).
3. Ouvrez `app/config.js` avec le Bloc-notes et remplacez :
   - `https://VOTRE-PROJET.supabase.co` par la Project URL
   - `VOTRE-CLE-PUBLIQUE-ANON` par la clé anon public
4. Enregistrez.

La clé anon est faite pour être publique : ce sont les droits de la base qui protègent les données. **Ne mettez jamais la clé `service_role`** dans ce fichier.

## Étape 6 — Mettre l'application en ligne (GitHub Pages, gratuit)

L'application est publiée depuis le dépôt GitHub **philbass/scea-guidal-recoltes** :

- Adresse de l'app : **https://philbass.github.io/scea-guidal-recoltes/**
- Code source : https://github.com/philbass/scea-guidal-recoltes

La publication est automatique : à chaque envoi sur la branche `main`, le fichier `.github/workflows/pages.yml` republie le dossier `app/` en une à deux minutes. Pour suivre une publication : onglet **Actions** du dépôt (coche verte = en ligne).

**Pour publier une modification** (depuis le dossier du projet, dans un terminal) :

```bash
git add -A
git commit -m "Description de la modification"
git push
```

Sans terminal, on peut aussi modifier un fichier directement sur github.com (icône crayon → **Commit changes**) : l'app se republie de la même façon.

**Pour réinstaller sur un autre compte GitHub** : créer un dépôt public, y envoyer le dossier du projet, puis **Settings** → **Pages** → **Source : GitHub Actions**. L'adresse devient `https://<compte>.github.io/<nom-du-dépôt>/`.

## Étape 7 — Premier essai

1. Ouvrez https://philbass.github.io/scea-guidal-recoltes/ et connectez-vous avec **admin**.
2. Onglet **Équipe** → **Modifier** sur votre compte : changez votre nom affiché et, si vous le souhaitez, votre identifiant de connexion (à la place de « admin »).
3. Onglet **Saisonniers** : ajoutez vos saisonniers. Onglet **Produits et tarifs** : saisissez le prix de chaque produit et le SMIC horaire.
4. Onglet **Équipe** : créez un compte pour chaque chef d'équipe (nom, identifiant, mot de passe, rôle « Chef d'équipe »), et si besoin pour chaque superviseur (rôle « Superviseur »).
5. Testez avec un compte chef sur un téléphone : il ne doit voir que l'écran de saisie. Un compte superviseur ne doit voir que les onglets Supervision et Analytics, sans bouton « Corriger ».

## Mises à jour de la base de données

Certaines évolutions de l'app demandent d'ajouter une fonction dans Supabase. Le fichier correspondant se trouve dans `supabase/` et commence par `maj-`. À faire **une seule fois** par fichier : **SQL Editor** → **New query** → coller le contenu → **Run**.

| Fichier | Apporte | À exécuter si |
|---|---|---|
| `maj-01-identifiant.sql` | Changer l'identifiant de connexion d'un compte | Toujours, après `schema.sql` |
| `maj-02-paie.sql` | Horaires matin et après-midi, paie au colis, à l'unité ou à l'heure, tarifs datés, SMIC, noms en portugais | Toujours, après `maj-01`. **Attention : efface les anciens produits et toutes les saisies de récolte déjà faites.** À exécuter juste avant de publier la version qui va avec. |

| `maj-03-suppression-saisonnier.sql` | Supprimer définitivement un saisonnier, avec toutes ses saisies | Toujours, après `maj-02`. N'efface rien au moment de l'exécution. |

| `maj-04-bottes-par-colis.sql` | Prix à la botte pour les produits au colis (Radis 25, Oignons 15, Ciboule 12, Persil 40 bottes par colis) | Toujours, après `maj-03`. N'efface rien. |

| `maj-05-demi-journees.sql` | Saisie séparée du matin et de l'après-midi, absences par demi-journée (les récoltes déjà saisies sont classées « matin ») | Toujours, après `maj-04`, **avant** de publier la version qui va avec. N'efface rien. |

| `maj-06-securite-et-controles.sql` | Comptes créés seulement depuis une invitation récente de l'onglet Équipe ; « aujourd'hui » calculé à l'heure de Paris ; contrôles des saisies par la base (pas de date future, pas de quantité négative, horaires obligatoires) ; correction d'une journée en une seule opération ; nombre de bottes par colis daté avec le prix (le changer ne modifie plus la paie passée) | Toujours, après `maj-05`. N'efface aucune saisie (supprime seulement les invitations de compte restées en attente). L'app fonctionne avant et après : à exécuter dès que possible. Peut être relancé sans risque. |

| `maj-07-journal.sql` | Journal des modifications : chaque saisie, correction ou suppression est notée (quand, par qui, avant / après), visible par le responsable dans « Corriger la saisie » | Après `maj-06`. N'efface rien. L'app fonctionne avant et après. Peut être relancé sans risque. |

| `maj-08-prix-6-decimales.sql` | Prix des produits avec jusqu'à 6 chiffres après la virgule (ex. 0,123456 €), tous affichés | Après `maj-07`. N'efface rien. L'app fonctionne avant et après, mais sans ce fichier la base arrondit les nouveaux prix à 3 décimales (l'app le signale). Peut être relancé sans risque. |

| `maj-09-suppression-produit.sql` | Bouton « Supprimer » dans « Modifier » d'un produit (écran Produits et tarifs). Un produit qui a déjà des saisies ne peut pas être supprimé : il faut le masquer | Après `maj-08`. N'efface rien. L'app fonctionne avant et après (sans ce fichier, le bouton affiche un message de mise à jour). Peut être relancé sans risque. |

| `maj-10-superviseur-et-suppression-compte.sql` | Rôle **Superviseur** (consulte la supervision, les montants, imprime les fiches et exporte, sans rien pouvoir modifier) ; bouton « Supprimer » dans « Modifier » d'un compte (onglet Équipe). Un compte qui a déjà saisi ou corrigé quelque chose ne peut pas être supprimé : il faut le désactiver | Après `maj-09`, **avant** de créer le premier compte superviseur. N'efface rien. L'app fonctionne avant et après (sans ce fichier, créer un superviseur ou supprimer un compte affiche un message de mise à jour). Peut être relancé sans risque. |

| `maj-11-saisie-anticipee.sql` | **Saisie à l'avance** : on peut saisir une demi-journée jusqu'à 7 jours après aujourd'hui (par exemple pour le lendemain), pour le chef d'équipe comme pour le responsable | Après `maj-10`. N'efface rien. L'app fonctionne avant et après (sans ce fichier, une saisie à une date future affiche un message de mise à jour). Peut être relancé sans risque. |
| `maj-12-colis-equipe.sql` | **Colis de l'équipe** : sous la liste des saisonniers (écran Saisie), le chef ou le responsable saisit le total de colis faits par toute l'équipe, le matin et l'après-midi, pour les produits récoltés payés à l'heure (case « Compter les colis de l'équipe » dans Produits et tarifs, cochée au départ pour les choux, la courgette, le panais, le céleri et le brocoli). Ces colis apparaissent dans la Supervision et dans Analytics (coût par colis, colis par heure ; s'ils manquent pour une demi-journée, ils sont estimés et marqués « estimé »). Ils n'entrent pas dans la paie | Après `maj-11`. N'efface rien. L'app fonctionne avant et après (sans ce fichier, le bloc « Colis de l'équipe » n'apparaît pas et le responsable voit un message). Peut être relancé sans risque. |
| `maj-13-stock-fin-de-mois.sql` | **Stock de fin de mois** : le dernier jour travaillé de chaque mois (le dernier jour, ou le samedi si le mois finit un dimanche), un bandeau rouge en haut de l'écran Saisie rappelle de saisir le nombre de colis en stock au hangar, produit par produit (produits au colis et produits à l'heure dont on compte les colis de l'équipe), dans le bloc « Stock de fin de mois » sous la liste. Le bandeau passe au vert une fois le stock enregistré. S'il est oublié, un bandeau de rappel s'affiche pendant les 7 jours suivants (orange, rouge le dernier jour) en haut de l'écran Saisie du chef et du responsable, et de la Supervision du superviseur ; son bouton ouvre directement la saisie du stock. Le chef peut le corriger pendant 7 jours, le responsable toujours ; le responsable et le superviseur le voient dans la Supervision | Après `maj-12`. N'efface rien. L'app fonctionne avant et après (sans ce fichier, ni bandeau ni bloc ; le responsable voit le message de mise à jour). Peut être relancé sans risque. |

Exécutez les fichiers dans l'ordre de leur numéro.

`maj-02` est protégé : s'il a déjà été exécuté, il s'arrête avec un message sans rien effacer. Avant chaque mise à jour de la base, faites par précaution un export Excel du mois en cours (onglet **Supervision**).

## Tester en local (mode démo)

Pour essayer une nouvelle version sur l'ordinateur avant de la publier, sans toucher à la vraie base :

1. Dans le dossier `outils`, clic droit sur `serveur-local.ps1` → **Exécuter avec PowerShell**. Laissez la fenêtre ouverte.
2. Ouvrez **http://localhost:8080/?demo** dans le navigateur.
3. Choisissez « responsable », « chef d'équipe » ou « superviseur ». Les données sont fictives et restent dans ce navigateur. Le bouton **Réinitialiser la démo** les remet à zéro.

Sans `?demo` dans l'adresse, la version locale se connecte à la vraie base.

## Sans réseau aux champs

Une fois ouverte au moins une fois avec du réseau, l'app s'ouvre aussi sans réseau. Les saisies validées sans réseau sont gardées sur le téléphone (badge « En attente d'envoi ») et envoyées automatiquement dès le retour du réseau. Le bouton **Envoyer maintenant** force l'envoi. Si le serveur refuse une saisie en attente (date hors période, par exemple), elle reste affichée avec le motif et un bouton **Supprimer**.

Ne videz pas les données du navigateur du téléphone tant qu'il reste des saisies en attente.

## Installer l'app sur le téléphone

- **Android (Chrome)** : ouvrir l'adresse → menu ⋮ → **Ajouter à l'écran d'accueil**.
- **iPhone (Safari)** : ouvrir l'adresse → bouton Partager → **Sur l'écran d'accueil**.

L'app s'ouvre alors en plein écran avec l'icône du radis, et la personne reste connectée.

---

## Qui peut faire quoi

| | Chef d'équipe | Superviseur | Responsable |
|---|---|---|---|
| Saisir les récoltes | Oui, des 7 jours précédents aux 7 jours suivants (heure de Paris ; saisie à l'avance avec `maj-11`) | Non | Oui, tout le passé et jusqu'à 7 jours à l'avance |
| Voir le tableau de bord, imprimer les fiches, exporter | Non | Oui (lecture seule) | Oui |
| Onglet **Analytics** : coûts de production du mois par produit, fiche récapitulative imprimable, export Excel | Non | Oui (lecture seule) | Oui |
| Saisir les colis de l'équipe (produits à l'heure), sous la liste des saisonniers | Oui, des 7 jours précédents aux 7 jours suivants | Non (les voit dans la Supervision) | Oui |
| Saisir le **stock de fin de mois** (dernier jour travaillé du mois) | Oui, le jour même et pendant les 7 jours suivants (jamais à l'avance) | Non (le voit dans la Supervision) | Oui, à tout moment |
| Corriger ou supprimer une saisie | Non (il peut refaire la saisie du jour) | Non | Oui |
| Gérer saisonniers et produits | Non | Non | Oui |
| Voir les prix, le SMIC et les montants | Non | Oui | Oui |
| Créer, modifier, supprimer des comptes, changer les mots de passe | Non | Non | Oui |

Ces règles sont appliquées par la base de données elle-même, pas seulement par l'affichage.

## En cas de problème

| Message | Solution |
|---|---|
| « Configuration à terminer » | `config.js` n'est pas rempli (étape 5) |
| « Compte pas encore confirmé » | Désactiver **Confirm email** (étape 3) |
| « Compte non activé » | Le compte a été désactivé dans **Équipe**, ou il a été créé dans Supabase sans invitation. Recréez-le depuis l'onglet Équipe. |
| « Pas de connexion » au démarrage | Le téléphone n'a pas de réseau. Ce n'est pas un problème de compte : touchez **Réessayer** une fois le réseau revenu. |
| « La base a refusé la création du compte » | L'invitation a expiré (plus de 15 minutes) : recréez simplement le compte depuis l'onglet Équipe. |
| « Identifiant ou mot de passe incorrect » | Le responsable peut changer le mot de passe dans **Équipe** → **Mot de passe** |
| « La base doit être mise à jour » | Exécuter le fichier `supabase/maj-…sql` indiqué (voir « Mises à jour de la base de données ») |
| L'app affiche encore l'ancienne version | Attendre la fin de la publication (onglet **Actions** sur GitHub), puis recharger la page |
| Les nouvelles saisies n'apparaissent pas toutes seules | Supabase → **Database** → **Publications** → `supabase_realtime` : vérifier que `recoltes` et `presences` sont cochés |

**Projet gratuit Supabase** : il se met en pause après 7 jours sans aucune utilisation. Pendant la saison, l'usage quotidien l'évite. Hors saison, le robot **Garder Supabase actif** (fichier `.github/workflows/anti-pause-supabase.yml`) interroge la base tous les 3 jours pour l'éviter ; il se suit dans l'onglet **Actions** du dépôt (bouton **Run workflow** pour le lancer à la main). Si le projet s'est quand même mis en pause, il suffit de le relancer depuis le tableau de bord Supabase (**Restore project**).

## Check-list de début de saison

1. Ouvrir https://supabase.com : si le projet est en pause, cliquer **Restore project** et attendre qu'il soit prêt (quelques minutes).
2. Se connecter à l'app comme responsable et vérifier que le tableau de bord s'affiche.
3. **Produits et tarifs** : mettre à jour les prix et le SMIC « à partir du » premier jour de la saison.
4. **Saisonniers** : réactiver ceux qui reviennent, ajouter les nouveaux, marquer partis les autres.
5. **Équipe** : vérifier les comptes des chefs d'équipe (désactiver ceux qui ne reviennent pas).
6. Sur chaque téléphone de chef : ouvrir l'app une fois avec du réseau (pour qu'elle fonctionne ensuite sans réseau) et faire une saisie d'essai, effacée ensuite.
