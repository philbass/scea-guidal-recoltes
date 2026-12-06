-- =====================================================================
--  SCEA Guidal · Mise à jour 12 : colis de l'équipe (produits à l'heure)
--  À exécuter UNE SEULE FOIS dans Supabase > SQL Editor > New query > Run.
--  (Peut être relancé sans risque.)
--
--  Pour les produits récoltés payés à l'heure (choux, courgette, brocoli…),
--  le chef d'équipe ou le responsable saisit, sous la liste des saisonniers,
--  le TOTAL de colis faits par toute l'équipe, le matin et l'après-midi.
--  Ces colis servent à la supervision et à l'onglet Analytics (coût par colis,
--  colis par heure). Ils n'entrent pas dans la paie.
--
--    - legumes.compte_colis : case « Compter les colis de l'équipe » d'un produit
--      à l'heure (cochée au départ pour les produits récoltés, pas pour
--      l'épluchage, la plantation ni le binage) ;
--    - table colis_equipe : un nombre de colis par jour, demi-journée et produit ;
--    - fonction enregistrer_colis_equipe : enregistre une demi-journée en une fois ;
--    - mêmes droits que les saisies : chef de J-7 à J+7, responsable tout,
--      superviseur en lecture seulement ;
--    - supprimer_compte refuse aussi un compte qui a saisi des colis.
--
--  N'efface rien. L'app fonctionne avant et après (sans ce fichier, le bloc
--  « Colis de l'équipe » n'apparaît pas, et le responsable voit un message).
-- =====================================================================

begin;

-- 1. Produits : quels produits « à l'heure » comptent les colis de l'équipe
alter table public.legumes add column if not exists compte_colis boolean not null default false;
-- cochée une seule fois au départ (si aucun produit ne l'est encore) : on ne défait pas les choix du responsable
update public.legumes set compte_colis = true
 where mode = 'heure'
   and nom in ('Chou-fleur', 'Chou vert', 'Chou blanc', 'Chou rouge', 'Courgette', 'Panais', 'Céleri branche', 'Brocoli')
   and not exists (select 1 from public.legumes where compte_colis);

-- 2. Colis faits par l'équipe : une ligne par jour, demi-journée et produit
create table if not exists public.colis_equipe (
  id          bigint generated always as identity primary key,
  date        date not null,
  periode     text not null check (periode in ('matin', 'am')),
  legume_id   bigint not null references public.legumes (id),
  colis       numeric(10, 2) not null check (colis >= 0),
  saisi_par   uuid references public.profils (id),
  corrige_par uuid references public.profils (id),
  modifie_le  timestamptz not null default now(),
  constraint colis_equipe_unique unique (date, periode, legume_id)
);
create index if not exists colis_equipe_date_idx on public.colis_equipe (date);
alter table public.colis_equipe enable row level security;

-- qui a saisi, qui a corrigé (même fonction que pour les récoltes)
drop trigger if exists colis_equipe_auteur on public.colis_equipe;
create trigger colis_equipe_auteur
  before insert or update on public.colis_equipe
  for each row execute function public.recolte_auteur();

-- 3. Droits : comme les saisies (le superviseur lit seulement)
drop policy if exists "colis_equipe_lecture" on public.colis_equipe;
create policy "colis_equipe_lecture" on public.colis_equipe for select to authenticated
  using (public.mon_role() in ('responsable', 'superviseur')
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));
drop policy if exists "colis_equipe_ajout" on public.colis_equipe;
create policy "colis_equipe_ajout" on public.colis_equipe for insert to authenticated
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris() + 7));
drop policy if exists "colis_equipe_modif" on public.colis_equipe;
create policy "colis_equipe_modif" on public.colis_equipe for update to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7))
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris() + 7));
drop policy if exists "colis_equipe_suppression" on public.colis_equipe;
create policy "colis_equipe_suppression" on public.colis_equipe for delete to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));

-- 4. Enregistrement d'une demi-journée : p_colis = {"id du produit": nombre de colis, …}
--    0 ou vide = on retire la ligne. Les droits ci-dessus s'appliquent (security invoker).
create or replace function public.enregistrer_colis_equipe(p_date date, p_periode text, p_colis jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare
  q jsonb := coalesce(p_colis, '{}'::jsonb);
  k text;
  v numeric;
begin
  if p_periode not in ('matin', 'am') then
    raise exception 'Période invalide';
  end if;
  if p_date > public.jour_paris() + 7 then
    raise exception 'Impossible d''enregistrer une saisie plus de 7 jours à l''avance';
  end if;
  if exists (select 1 from jsonb_each_text(q) where value::numeric < 0) then
    raise exception 'Une quantité négative est impossible';
  end if;
  if exists (select 1 from jsonb_each_text(q) x
              where not exists (select 1 from public.legumes l
                                 where l.id = x.key::bigint and l.mode = 'heure' and l.compte_colis)) then
    raise exception 'Colis de l''équipe : produit non prévu pour le comptage des colis';
  end if;
  for k, v in select key, value::numeric from jsonb_each_text(q) loop
    if v > 0 then
      insert into public.colis_equipe (date, periode, legume_id, colis)
      values (p_date, p_periode, k::bigint, v)
      on conflict (date, periode, legume_id)
      do update set colis = excluded.colis
      where public.colis_equipe.colis is distinct from excluded.colis;
    else
      delete from public.colis_equipe where date = p_date and periode = p_periode and legume_id = k::bigint;
    end if;
  end loop;
end $$;

revoke all on function public.enregistrer_colis_equipe(date, text, jsonb) from public, anon;
grant execute on function public.enregistrer_colis_equipe(date, text, jsonb) to authenticated;

-- 5. Suppression d'un compte : refusée aussi si la personne a saisi ou corrigé des colis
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
  if exists (select 1 from public.recoltes     where saisi_par = p_user or corrige_par = p_user)
     or exists (select 1 from public.presences    where saisi_par = p_user or corrige_par = p_user)
     or exists (select 1 from public.colis_equipe where saisi_par = p_user or corrige_par = p_user) then
    raise exception 'Compte avec des saisies : suppression impossible, désactivez-le';
  end if;
  delete from auth.users where id = p_user;
end $$;

revoke all on function public.supprimer_compte(uuid) from public, anon;
grant execute on function public.supprimer_compte(uuid) to authenticated;

-- 6. Temps réel : l'écran se met à jour quand l'équipe saisit des colis
do $$ begin
  alter publication supabase_realtime add table public.colis_equipe;
exception when duplicate_object then null; end $$;

commit;
