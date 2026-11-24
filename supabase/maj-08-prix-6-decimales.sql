-- =====================================================================
--  SCEA Guidal · Mise à jour 08 : prix des produits avec 6 décimales
--  À exécuter UNE SEULE FOIS dans Supabase > SQL Editor > New query > Run,
--  après maj-07. Peut être relancé sans risque. N'EFFACE RIEN.
--
--  Les prix des produits (table tarifs) acceptaient 3 chiffres après la
--  virgule ; ils en acceptent désormais 6 (ex. 0,123456 €). Les prix déjà
--  enregistrés sont conservés tels quels. Les montants de paie restent
--  arrondis au centime, ligne par ligne.
--  Sans cette mise à jour, l'app fonctionne mais la base arrondit les
--  nouveaux prix à 3 décimales (l'app le signale).
-- =====================================================================

begin;

alter table public.tarifs alter column prix type numeric(12, 6);

commit;
