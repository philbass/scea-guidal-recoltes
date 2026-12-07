-- =====================================================================
--  SCEA Guidal · Mise à jour 13 : stock de colis en fin de mois
--  À exécuter UNE SEULE FOIS dans Supabase > SQL Editor > New query > Run,
--  APRÈS maj-12-colis-equipe.sql. (Peut être relancé sans risque.)
--
--  Le dernier jour travaillé de chaque mois (le dernier jour du mois, ou le
--  samedi si le mois se termine un dimanche), le chef d'équipe ou le
--  responsable saisit, sur l'écran de saisie, le nombre de colis en stock
--  au hangar pour chaque produit :
--    - produits payés au colis (Radis, Oignons, Ciboule, Persil…) ;
--    - produits à l'heure cochés « Compter les colis de l'équipe ».
--
--    - table stock_fin_mois : un nombre de colis par mois et par produit
--      (date = jour du comptage, mois = 1er jour du mois) ;
--    - fonction enregistrer_stock : enregistre tout le stock du mois en une fois ;
--    - droits : chef pendant 7 jours après le jour du comptage, responsable
--      toujours, superviseur en lecture seulement (affiché en Supervision) ;
--    - supprimer_compte refuse aussi un compte qui a saisi un stock.
--
--  N'efface rien. L'app fonctionne avant et après (sans ce fichier, le
--  bandeau et le bloc « Stock de fin de mois » n'apparaissent pas, et le
--  responsable voit un message).
-- =====================================================================

begin;

-- 1. Dernier jour travaillé d'un mois : le dernier jour, ou le samedi si c'est un dimanche
create or replace function public.dernier_jour_travaille(p_jour date)
returns date language sql immutable set search_path = public as $$
  select case when extract(dow from d) = 0 then d - 1 else d end
    from (select (date_trunc('month', p_jour) + interval '1 month - 1 day')::date as d) x
$$;
grant execute on function public.dernier_jour_travaille(date) to authenticated;

-- 2. Stock : une ligne par mois et par produit (0 = stock compté, vide)
create table if not exists public.stock_fin_mois (
  id          bigint generated always as identity primary key,
  mois        date not null check (mois = date_trunc('month', mois)::date),
  date        date not null,
  legume_id   bigint not null references public.legumes (id),
  colis       numeric(10, 2) not null check (colis >= 0),
  saisi_par   uuid references public.profils (id),
  corrige_par uuid references public.profils (id),
  modifie_le  timestamptz not null default now(),
  constraint stock_fin_mois_unique unique (mois, legume_id)
);
create index if not exists stock_fin_mois_date_idx on public.stock_fin_mois (date);
alter table public.stock_fin_mois enable row level security;

-- qui a saisi, qui a corrigé (même fonction que pour les récoltes)
drop trigger if exists stock_fin_mois_auteur on public.stock_fin_mois;
create trigger stock_fin_mois_auteur
  before insert or update on public.stock_fin_mois
  for each row execute function public.recolte_auteur();

-- 3. Droits : chef pendant 7 jours après le comptage (jamais à l'avance), responsable toujours,
--    superviseur en lecture seulement
drop policy if exists "stock_lecture" on public.stock_fin_mois;
create policy "stock_lecture" on public.stock_fin_mois for select to authenticated
  using (public.mon_role() in ('responsable', 'superviseur')
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));
drop policy if exists "stock_ajout" on public.stock_fin_mois;
create policy "stock_ajout" on public.stock_fin_mois for insert to authenticated
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris()));
drop policy if exists "stock_modif" on public.stock_fin_mois;
create policy "stock_modif" on public.stock_fin_mois for update to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris()))
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris()));
drop policy if exists "stock_suppression" on public.stock_fin_mois;
create policy "stock_suppression" on public.stock_fin_mois for delete to authenticated
  using (public.mon_role() = 'responsable');

-- 4. Enregistrement du stock d'un mois : p_date = jour du comptage (dernier jour travaillé),
--    p_colis = {"id du produit": nombre de colis, …}. Les droits ci-dessus s'appliquent (security invoker).
create or replace function public.enregistrer_stock(p_date date, p_colis jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare
  q jsonb := coalesce(p_colis, '{}'::jsonb);
  m date := date_trunc('month', p_date)::date;
  k text;
  v numeric;
begin
  if p_date is null or p_date <> public.dernier_jour_travaille(p_date) then
    raise exception 'Stock : le stock se saisit le dernier jour travaillé du mois';
  end if;
  if p_date > public.jour_paris() then
    raise exception 'Stock : impossible de saisir le stock à l''avance';
  end if;
  if exists (select 1 from jsonb_each_text(q) where value::numeric < 0) then
    raise exception 'Une quantité négative est impossible';
  end if;
  if exists (select 1 from jsonb_each_text(q) x
              where not exists (select 1 from public.legumes l
                                 where l.id = x.key::bigint
                                   and (l.mode = 'colis' or (l.mode = 'heure' and l.compte_colis)))) then
    raise exception 'Stock : produit non prévu pour le stock de colis';
  end if;
  for k, v in select key, value::numeric from jsonb_each_text(q) loop
    insert into public.stock_fin_mois (mois, date, legume_id, colis)
    values (m, p_date, k::bigint, v)
    on conflict (mois, legume_id)
    do update set colis = excluded.colis, date = excluded.date
    where public.stock_fin_mois.colis is distinct from excluded.colis;
  end loop;
end $$;

revoke all on function public.enregistrer_stock(date, jsonb) from public, anon;
grant execute on function public.enregistrer_stock(date, jsonb) to authenticated;

-- 5. Suppression d'un compte : refusée aussi si la personne a saisi ou corrigé un stock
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
  if exists (select 1 from public.recoltes       where saisi_par = p_user or corrige_par = p_user)
     or exists (select 1 from public.presences      where saisi_par = p_user or corrige_par = p_user)
     or exists (select 1 from public.colis_equipe   where saisi_par = p_user or corrige_par = p_user)
     or exists (select 1 from public.stock_fin_mois where saisi_par = p_user or corrige_par = p_user) then
    raise exception 'Compte avec des saisies : suppression impossible, désactivez-le';
  end if;
  delete from auth.users where id = p_user;
end $$;

revoke all on function public.supprimer_compte(uuid) from public, anon;
grant execute on function public.supprimer_compte(uuid) to authenticated;

-- 6. Temps réel : la supervision se met à jour quand le stock est saisi
do $$ begin
  alter publication supabase_realtime add table public.stock_fin_mois;
exception when duplicate_object then null; end $$;

commit;
