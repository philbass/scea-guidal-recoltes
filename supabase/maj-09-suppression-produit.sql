-- =====================================================================
--  SCEA Guidal · Mise à jour 09 : supprimer un produit
--  À exécuter UNE SEULE FOIS dans Supabase > SQL Editor > New query > Run.
--  (Peut être relancé sans risque.)
--
--  Permet au responsable (et à lui seul) de supprimer un produit
--  (bouton « Supprimer » dans « Modifier », écran Produits et tarifs).
--  Ses prix (tarifs) sont effacés avec lui.
--
--  Protection de la paie : un produit qui a déjà des saisies ne peut PAS
--  être supprimé (la base le refuse) ; il faut le masquer.
--
--  N'efface rien au moment de l'exécution.
-- =====================================================================

begin;

drop policy if exists "legumes_suppression" on public.legumes;
create policy "legumes_suppression" on public.legumes for delete to authenticated
  using (public.mon_role() = 'responsable');

commit;
