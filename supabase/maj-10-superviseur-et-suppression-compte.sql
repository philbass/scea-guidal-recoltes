-- =====================================================================
--  SCEA Guidal · Mise à jour 10 : rôle « Superviseur » et suppression d'un compte
--  À exécuter UNE SEULE FOIS dans Supabase > SQL Editor > New query > Run.
--  (Peut être relancé sans risque.)
--
--  1. Nouveau rôle « superviseur » :
--     - lit tout ce qu'affiche l'onglet Supervision : saisies, horaires,
--       prix, SMIC, montants, noms des comptes (« Saisi par ») ;
--     - peut imprimer les fiches et exporter (cela se passe dans l'app) ;
--     - ne peut RIEN modifier : ni saisie, ni correction, ni saisonnier,
--       ni produit, ni tarif, ni compte. C'est la base qui le refuse.
--  2. Fonction supprimer_compte : le responsable supprime un compte de
--     l'équipe (bouton « Supprimer » dans « Modifier », onglet Équipe).
--     Refusée si la personne a déjà saisi ou corrigé des récoltes ou des
--     horaires (la trace « Saisi par » serait perdue) : il faut alors
--     désactiver le compte. On ne peut pas supprimer son propre compte.
--
--  N'efface rien au moment de l'exécution.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Le rôle « superviseur » est accepté dans les invitations et les profils
-- ---------------------------------------------------------------------
do $$
declare c record;
begin
  for c in select conrelid::regclass as t, conname from pg_constraint
            where contype = 'c' and conrelid in ('public.invitations'::regclass, 'public.profils'::regclass)
              and pg_get_constraintdef(oid) ilike '%role%'
  loop
    execute format('alter table %s drop constraint %I', c.t, c.conname);
  end loop;
end $$;

alter table public.invitations add constraint invitations_role_check
  check (role in ('chef', 'responsable', 'superviseur'));
alter table public.profils add constraint profils_role_check
  check (role in ('chef', 'responsable', 'superviseur'));

-- ---------------------------------------------------------------------
-- 2. Lecture seule pour le superviseur
--    (aucune politique d'ajout, de modification ou de suppression ne le cite :
--     toute écriture de sa part est refusée par la base)
-- ---------------------------------------------------------------------
drop policy if exists "profils_lecture" on public.profils;
create policy "profils_lecture" on public.profils for select to authenticated
  using (id = auth.uid() or public.mon_role() in ('responsable', 'superviseur'));

drop policy if exists "recoltes_lecture" on public.recoltes;
create policy "recoltes_lecture" on public.recoltes for select to authenticated
  using (public.mon_role() in ('responsable', 'superviseur')
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));

drop policy if exists "presences_lecture" on public.presences;
create policy "presences_lecture" on public.presences for select to authenticated
  using (public.mon_role() in ('responsable', 'superviseur')
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));

drop policy if exists "tarifs_lecture_superviseur" on public.tarifs;
create policy "tarifs_lecture_superviseur" on public.tarifs for select to authenticated
  using (public.mon_role() = 'superviseur');

drop policy if exists "smic_lecture_superviseur" on public.smic;
create policy "smic_lecture_superviseur" on public.smic for select to authenticated
  using (public.mon_role() = 'superviseur');

-- ---------------------------------------------------------------------
-- 3. Suppression d'un compte par le responsable
-- ---------------------------------------------------------------------
create or replace function public.supprimer_compte(p_user uuid)
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if coalesce(public.mon_role(), '') <> 'responsable' then
    raise exception 'Réservé au responsable';
  end if;
  if p_user = auth.uid() then
    raise exception 'Vous ne pouvez pas supprimer votre propre compte';
  end if;
  if not exists (select 1 from public.profils where id = p_user) then
    raise exception 'Compte introuvable';
  end if;
  if exists (select 1 from public.recoltes  where saisi_par = p_user or corrige_par = p_user)
     or exists (select 1 from public.presences where saisi_par = p_user or corrige_par = p_user) then
    raise exception 'Compte avec des saisies : suppression impossible, désactivez-le';
  end if;
  -- le profil part avec le compte de connexion (cascade)
  delete from auth.users where id = p_user;
end $$;

revoke all on function public.supprimer_compte(uuid) from public, anon;
grant execute on function public.supprimer_compte(uuid) to authenticated;

commit;
