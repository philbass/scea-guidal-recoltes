-- =====================================================================
--  SCEA Guidal · Suivi des récoltes — base COMPLÈTE pour une NOUVELLE installation
--  À coller en une seule fois dans Supabase > SQL Editor > New query > Run.
--
--  Ce fichier donne directement la base à jour (équivalent de schema.sql suivi
--  de maj-01 à maj-13). Pour une base DÉJÀ installée, ne l'utilisez pas :
--  exécutez seulement les fichiers maj-0N qui manquent.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

begin;

-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------

-- Comptes prévus par le responsable, en attente de création (valables 15 minutes)
create table if not exists public.invitations (
  identifiant text primary key check (identifiant ~ '^[a-z0-9._-]{2,40}$'),
  nom         text not null,
  role        text not null constraint invitations_role_check check (role in ('chef', 'responsable', 'superviseur')),
  created_at  timestamptz not null default now()
);

-- Utilisateurs de l'application (chefs d'équipe, superviseurs et responsables)
create table if not exists public.profils (
  id          uuid primary key references auth.users (id) on delete cascade,
  identifiant text not null unique,
  nom         text not null,
  role        text not null constraint profils_role_check check (role in ('chef', 'responsable', 'superviseur')),
  actif       boolean not null default true,
  created_at  timestamptz not null default now()
);

create table if not exists public.saisonniers (
  id         bigint generated always as identity primary key,
  nom        text not null,
  prenom     text not null,
  actif      boolean not null default true,
  created_at timestamptz not null default now()
);

-- Produits et tâches : mode de paie au colis, à l'unité ou à l'heure
create table if not exists public.legumes (
  id               bigint generated always as identity primary key,
  nom              text not null,
  actif            boolean not null default true,
  ordre            integer not null default 0,
  mode             text not null default 'colis' check (mode in ('colis', 'unite', 'heure')),
  nom_pt           text,
  bottes_par_colis integer not null default 1 check (bottes_par_colis > 0)
);

-- Une ligne = une quantité d'un produit pour un saisonnier, un jour, le matin ou l'après-midi
create table if not exists public.recoltes (
  id            bigint generated always as identity primary key,
  date          date not null,
  saisonnier_id bigint not null references public.saisonniers (id) on delete cascade,
  legume_id     bigint not null references public.legumes (id),
  quantite      numeric(10, 2) not null check (quantite >= 0),
  saisi_par     uuid references public.profils (id),
  corrige_par   uuid references public.profils (id),
  modifie_le    timestamptz not null default now(),
  periode       text not null default 'matin' check (periode in ('matin', 'am')),
  constraint recoltes_jour_periode_unique unique (date, saisonnier_id, legume_id, periode)
);
create index if not exists recoltes_date_idx on public.recoltes (date);

-- Prix d'un produit (et bottes par colis) à partir d'une date
create table if not exists public.tarifs (
  id               bigint generated always as identity primary key,
  legume_id        bigint not null references public.legumes (id) on delete cascade,
  prix             numeric(12, 6) not null check (prix >= 0),
  depuis           date not null,
  bottes_par_colis integer check (bottes_par_colis > 0),
  unique (legume_id, depuis)
);

-- SMIC horaire brut à partir d'une date
create table if not exists public.smic (
  depuis date primary key,
  taux   numeric(10, 3) not null check (taux > 0)
);

-- Horaires d'un saisonnier pour une journée (matin et après-midi) et absences
create table if not exists public.presences (
  id            bigint generated always as identity primary key,
  date          date not null,
  saisonnier_id bigint not null references public.saisonniers (id) on delete cascade,
  matin_debut   time,
  matin_fin     time,
  am_debut      time,
  am_fin        time,
  saisi_par     uuid references public.profils (id),
  corrige_par   uuid references public.profils (id),
  modifie_le    timestamptz not null default now(),
  matin_absent  boolean not null default false,
  am_absent     boolean not null default false,
  unique (date, saisonnier_id),
  check ((matin_debut is null) = (matin_fin is null) and (matin_debut is null or matin_fin > matin_debut)),
  check ((am_debut is null) = (am_fin is null) and (am_debut is null or am_fin > am_debut))
);
create index if not exists presences_date_idx on public.presences (date);

-- Journal des modifications des saisies (lu par le responsable)
create table if not exists public.journal_saisies (
  id            bigint generated always as identity primary key,
  quand         timestamptz not null default now(),
  par           uuid,
  table_nom     text not null,
  action        text not null,
  date          date,
  saisonnier_id bigint,
  periode       text,
  legume_id     bigint,
  avant         jsonb,
  apres         jsonb
);
create index if not exists journal_saisies_jour_idx on public.journal_saisies (date, saisonnier_id);

-- ---------------------------------------------------------------------
-- 2. Fonctions
-- ---------------------------------------------------------------------

-- Rôle de la personne connectée ('chef', 'superviseur', 'responsable' ou null si compte inactif / inconnu)
create or replace function public.mon_role()
returns text language sql stable security definer set search_path = public as $$
  select role from public.profils where id = auth.uid() and actif
$$;


-- « Aujourd'hui » à l'heure de Paris
create or replace function public.jour_paris()
returns date language sql stable set search_path = public as $$
  select (now() at time zone 'Europe/Paris')::date
$$;


-- Crée le profil quand un compte invité est créé ; refuse toute autre inscription
create or replace function public.creer_profil()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  inv     public.invitations;
  ident   text := lower(split_part(new.email, '@', 1));
  domaine text := lower(split_part(new.email, '@', 2));
  premier boolean;
begin
  -- tant qu'aucun responsable n'existe (première installation), l'invitation « admin » reste valable sans limite de temps
  select not exists (select 1 from public.profils where role = 'responsable') into premier;

  select * into inv from public.invitations
   where identifiant = ident
     and (premier or created_at > now() - interval '15 minutes');

  if not found or domaine <> 'scea-guidal.app' then
    raise exception 'Invitation absente ou expirée : créez le compte depuis l''onglet Équipe de l''application';
  end if;

  insert into public.profils (id, identifiant, nom, role)
  values (new.id, ident, inv.nom, inv.role)
  on conflict (id) do nothing;
  delete from public.invitations where identifiant = ident;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.creer_profil();

-- Note automatiquement qui a saisi et qui a corrigé
create or replace function public.recolte_auteur()
returns trigger language plpgsql set search_path = public as $$
begin
  new.modifie_le := now();
  if tg_op = 'INSERT' then
    new.saisi_par := auth.uid();
    new.corrige_par := null;
  else
    new.saisi_par := old.saisi_par;
    new.corrige_par := case when auth.uid() is distinct from old.saisi_par then auth.uid() else old.corrige_par end;
  end if;
  return new;
end $$;

drop trigger if exists recoltes_auteur on public.recoltes;
create trigger recoltes_auteur
  before insert or update on public.recoltes
  for each row execute function public.recolte_auteur();
drop trigger if exists presences_auteur on public.presences;
create trigger presences_auteur
  before insert or update on public.presences
  for each row execute function public.recolte_auteur();

-- Journal des modifications
create or replace function public.journaliser()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r jsonb := to_jsonb(coalesce(new, old));
begin
  -- une mise à jour qui ne change que la date de modification n'est pas notée
  if tg_op = 'UPDATE' and (to_jsonb(new) - 'modifie_le' - 'corrige_par') = (to_jsonb(old) - 'modifie_le' - 'corrige_par') then
    return new;
  end if;
  insert into public.journal_saisies (par, table_nom, action, date, saisonnier_id, periode, legume_id, avant, apres)
  values (auth.uid(), tg_table_name, tg_op, (r ->> 'date')::date, (r ->> 'saisonnier_id')::bigint, r ->> 'periode',
          (r ->> 'legume_id')::bigint,
          case when tg_op = 'INSERT' then null else to_jsonb(old) end,
          case when tg_op = 'DELETE' then null else to_jsonb(new) end);
  return coalesce(new, old);
end $$;

drop trigger if exists recoltes_journal on public.recoltes;
create trigger recoltes_journal
  after insert or update or delete on public.recoltes
  for each row execute function public.journaliser();
drop trigger if exists presences_journal on public.presences;
create trigger presences_journal
  after insert or update or delete on public.presences
  for each row execute function public.journaliser();

-- Le responsable change le mot de passe d'un utilisateur
create or replace function public.changer_mot_de_passe(p_user uuid, p_mdp text)
returns void language plpgsql security definer set search_path = public, extensions, auth as $$
begin
  if coalesce(public.mon_role(), '') <> 'responsable' then
    raise exception 'Réservé au responsable';
  end if;
  if length(p_mdp) < 6 then
    raise exception 'Le mot de passe doit faire au moins 6 caractères';
  end if;
  update auth.users
     set encrypted_password = extensions.crypt(p_mdp, extensions.gen_salt('bf')),
         updated_at = now()
   where id = p_user;
end $$;

-- Le responsable change l'identifiant de connexion d'un utilisateur
create or replace function public.changer_identifiant(p_user uuid, p_ident text)
returns void language plpgsql security definer set search_path = public, auth as $$
declare
  v_domaine text;
  v_email   text;
begin
  if coalesce(public.mon_role(), '') <> 'responsable' then
    raise exception 'Réservé au responsable';
  end if;
  p_ident := lower(trim(p_ident));
  if p_ident !~ '^[a-z0-9._-]{2,40}$' then
    raise exception 'Identifiant invalide : lettres minuscules, chiffres, point ou tiret';
  end if;
  select split_part(email, '@', 2) into v_domaine from auth.users where id = p_user;
  if v_domaine is null or v_domaine = '' then
    raise exception 'Compte introuvable';
  end if;
  v_email := p_ident || '@' || v_domaine;
  if exists (select 1 from public.profils where identifiant = p_ident and id <> p_user)
     or exists (select 1 from auth.users where lower(email) = v_email and id <> p_user) then
    raise exception 'Cet identifiant existe déjà';
  end if;
  update auth.users set email = v_email, updated_at = now() where id = p_user;
  update auth.identities
     set identity_data = jsonb_set(identity_data, '{email}', to_jsonb(v_email)), updated_at = now()
   where user_id = p_user and provider = 'email';
  update public.profils set identifiant = p_ident where id = p_user;
end $$;

-- Saisie d'une demi-journée (horaires ou absence + quantités), avec les contrôles
create or replace function public.enregistrer_demi_journee(
  p_date date, p_saisonnier bigint, p_periode text,
  p_debut text, p_fin text, p_absent boolean, p_quantites jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare
  d   time := nullif(p_debut, '')::time;
  f   time := nullif(p_fin, '')::time;
  abs boolean := coalesce(p_absent, false);
  q   jsonb := coalesce(p_quantites, '{}'::jsonb);
  k   text;
  v   numeric;
  hh  numeric;
begin
  if p_periode not in ('matin', 'am') then
    raise exception 'Période invalide';
  end if;
  -- saisie anticipée : jusqu'à 7 jours à l'avance (maj-11)
  if p_date > public.jour_paris() + 7 then
    raise exception 'Impossible d''enregistrer une saisie plus de 7 jours à l''avance';
  end if;
  if abs then
    d := null; f := null;
  else
    if exists (select 1 from jsonb_each_text(q) where value::numeric < 0) then
      raise exception 'Une quantité négative est impossible';
    end if;
    if exists (select 1 from jsonb_each_text(q) where value::numeric > 0) and (d is null or f is null) then
      raise exception 'Horaires obligatoires pour enregistrer des quantités';
    end if;
    if (d is null) <> (f is null) then
      raise exception 'Horaires incomplets';
    end if;
    if d is not null and f <= d then
      raise exception 'L''heure de fin doit être après l''heure de début';
    end if;
    select coalesce(sum(x.value::numeric), 0) into hh
      from jsonb_each_text(q) x join public.legumes l on l.id = x.key::bigint
     where l.mode = 'heure' and x.value::numeric > 0;
    if d is not null and hh > extract(epoch from (f - d)) / 3600 + 0.0001 then
      raise exception 'Les heures à l''heure dépassent la présence';
    end if;
  end if;

  -- quantités de cette demi-journée
  for k, v in select key, value::numeric from jsonb_each_text(q) loop
    if v > 0 and not abs then
      insert into public.recoltes (date, saisonnier_id, legume_id, quantite, periode)
      values (p_date, p_saisonnier, k::bigint, v, p_periode)
      on conflict (date, saisonnier_id, legume_id, periode)
      do update set quantite = excluded.quantite
      where public.recoltes.quantite is distinct from excluded.quantite;
    else
      delete from public.recoltes
      where date = p_date and saisonnier_id = p_saisonnier and legume_id = k::bigint and periode = p_periode;
    end if;
  end loop;
  if abs then
    delete from public.recoltes where date = p_date and saisonnier_id = p_saisonnier and periode = p_periode;
  end if;

  -- horaires de cette demi-journée
  insert into public.presences (date, saisonnier_id) values (p_date, p_saisonnier)
  on conflict (date, saisonnier_id) do nothing;
  if p_periode = 'matin' then
    update public.presences set matin_debut = d, matin_fin = f, matin_absent = abs
     where date = p_date and saisonnier_id = p_saisonnier
       and (matin_debut, matin_fin, matin_absent) is distinct from (d, f, abs);
  else
    update public.presences set am_debut = d, am_fin = f, am_absent = abs
     where date = p_date and saisonnier_id = p_saisonnier
       and (am_debut, am_fin, am_absent) is distinct from (d, f, abs);
  end if;

  -- ligne d'horaires vide : on la retire
  delete from public.presences
   where date = p_date and saisonnier_id = p_saisonnier
     and matin_debut is null and am_debut is null and not matin_absent and not am_absent;
end $$;

-- Correction et effacement d'une journée par le responsable (tout ou rien)
create or replace function public.corriger_journee(p_date date, p_saisonnier bigint, p_matin jsonb, p_am jsonb)
returns void language plpgsql security invoker set search_path = public as $$
begin
  if coalesce(public.mon_role(), '') <> 'responsable' then
    raise exception 'Réservé au responsable';
  end if;
  perform public.enregistrer_demi_journee(p_date, p_saisonnier, 'matin',
    p_matin ->> 'debut', p_matin ->> 'fin', coalesce((p_matin ->> 'absent')::boolean, false), coalesce(p_matin -> 'quantites', '{}'::jsonb));
  perform public.enregistrer_demi_journee(p_date, p_saisonnier, 'am',
    p_am ->> 'debut', p_am ->> 'fin', coalesce((p_am ->> 'absent')::boolean, false), coalesce(p_am -> 'quantites', '{}'::jsonb));
end $$;

create or replace function public.effacer_journee(p_date date, p_saisonnier bigint)
returns void language plpgsql security invoker set search_path = public as $$
begin
  if coalesce(public.mon_role(), '') <> 'responsable' then
    raise exception 'Réservé au responsable';
  end if;
  delete from public.recoltes  where date = p_date and saisonnier_id = p_saisonnier;
  delete from public.presences where date = p_date and saisonnier_id = p_saisonnier;
end $$;

-- Le responsable supprime un compte de l'équipe (refusé si la personne a saisi ou corrigé quelque chose)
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
  delete from auth.users where id = p_user;
end $$;

revoke all on function public.supprimer_compte(uuid) from public, anon;
grant execute on function public.supprimer_compte(uuid) to authenticated;
revoke all on function public.changer_identifiant(uuid, text) from public, anon;
grant execute on function public.changer_identifiant(uuid, text) to authenticated;
revoke all on function public.changer_mot_de_passe(uuid, text) from public, anon;
grant execute on function public.changer_mot_de_passe(uuid, text) to authenticated;
revoke all on function public.enregistrer_demi_journee(date, bigint, text, text, text, boolean, jsonb) from public, anon;
grant execute on function public.enregistrer_demi_journee(date, bigint, text, text, text, boolean, jsonb) to authenticated;
revoke all on function public.corriger_journee(date, bigint, jsonb, jsonb) from public, anon;
grant execute on function public.corriger_journee(date, bigint, jsonb, jsonb) to authenticated;
revoke all on function public.effacer_journee(date, bigint) from public, anon;
grant execute on function public.effacer_journee(date, bigint) to authenticated;

-- ---------------------------------------------------------------------
-- 3. Droits d'accès (Row Level Security)
--    chef        : lit les listes, saisit aujourd'hui et les 7 jours précédents,
--                  ne voit jamais les prix, le SMIC, les montants ni le journal
--    superviseur : lit tout ce qu'affiche la supervision (saisies, prix, SMIC,
--                  montants, noms des comptes), ne modifie rien
--    responsable : tout
-- ---------------------------------------------------------------------
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.invitations, public.profils, public.saisonniers, public.legumes,
  public.recoltes, public.tarifs, public.smic, public.presences to authenticated;
grant select on public.journal_saisies to authenticated;
grant usage, select on all sequences in schema public to authenticated;

alter table public.invitations     enable row level security;
alter table public.profils         enable row level security;
alter table public.saisonniers     enable row level security;
alter table public.legumes         enable row level security;
alter table public.recoltes        enable row level security;
alter table public.tarifs          enable row level security;
alter table public.smic            enable row level security;
alter table public.presences       enable row level security;
alter table public.journal_saisies enable row level security;
drop policy if exists "invitations_responsable" on public.invitations;
create policy "invitations_responsable" on public.invitations for all to authenticated
  using (public.mon_role() = 'responsable') with check (public.mon_role() = 'responsable');

drop policy if exists "profils_lecture" on public.profils;
create policy "profils_lecture" on public.profils for select to authenticated
  using (id = auth.uid() or public.mon_role() in ('responsable', 'superviseur'));
drop policy if exists "profils_modif" on public.profils;
create policy "profils_modif" on public.profils for update to authenticated
  using (public.mon_role() = 'responsable') with check (public.mon_role() = 'responsable');

drop policy if exists "saisonniers_lecture" on public.saisonniers;
create policy "saisonniers_lecture" on public.saisonniers for select to authenticated
  using (public.mon_role() is not null);
drop policy if exists "saisonniers_ajout" on public.saisonniers;
create policy "saisonniers_ajout" on public.saisonniers for insert to authenticated
  with check (public.mon_role() = 'responsable');
drop policy if exists "saisonniers_modif" on public.saisonniers;
create policy "saisonniers_modif" on public.saisonniers for update to authenticated
  using (public.mon_role() = 'responsable') with check (public.mon_role() = 'responsable');

drop policy if exists "legumes_lecture" on public.legumes;
create policy "legumes_lecture" on public.legumes for select to authenticated
  using (public.mon_role() is not null);
drop policy if exists "legumes_ajout" on public.legumes;
create policy "legumes_ajout" on public.legumes for insert to authenticated
  with check (public.mon_role() = 'responsable');
drop policy if exists "legumes_modif" on public.legumes;
create policy "legumes_modif" on public.legumes for update to authenticated
  using (public.mon_role() = 'responsable') with check (public.mon_role() = 'responsable');
-- maj-09 : suppression d'un produit (refusée par la base s'il a des saisies)
drop policy if exists "legumes_suppression" on public.legumes;
create policy "legumes_suppression" on public.legumes for delete to authenticated
  using (public.mon_role() = 'responsable');

drop policy if exists "saisonniers_suppression" on public.saisonniers;
create policy "saisonniers_suppression" on public.saisonniers for delete to authenticated
  using (public.mon_role() = 'responsable');

drop policy if exists "tarifs_responsable" on public.tarifs;
create policy "tarifs_responsable" on public.tarifs for all to authenticated
  using (public.mon_role() = 'responsable') with check (public.mon_role() = 'responsable');
drop policy if exists "tarifs_lecture_superviseur" on public.tarifs;
create policy "tarifs_lecture_superviseur" on public.tarifs for select to authenticated
  using (public.mon_role() = 'superviseur');

drop policy if exists "smic_responsable" on public.smic;
create policy "smic_responsable" on public.smic for all to authenticated
  using (public.mon_role() = 'responsable') with check (public.mon_role() = 'responsable');
drop policy if exists "smic_lecture_superviseur" on public.smic;
create policy "smic_lecture_superviseur" on public.smic for select to authenticated
  using (public.mon_role() = 'superviseur');

drop policy if exists "recoltes_lecture" on public.recoltes;
create policy "recoltes_lecture" on public.recoltes for select to authenticated
  using (public.mon_role() in ('responsable', 'superviseur')
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));
drop policy if exists "recoltes_ajout" on public.recoltes;
create policy "recoltes_ajout" on public.recoltes for insert to authenticated
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris() + 7));
drop policy if exists "recoltes_modif" on public.recoltes;
create policy "recoltes_modif" on public.recoltes for update to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7))
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris() + 7));
drop policy if exists "recoltes_suppression" on public.recoltes;
create policy "recoltes_suppression" on public.recoltes for delete to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));

drop policy if exists "presences_lecture" on public.presences;
create policy "presences_lecture" on public.presences for select to authenticated
  using (public.mon_role() in ('responsable', 'superviseur')
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));
drop policy if exists "presences_ajout" on public.presences;
create policy "presences_ajout" on public.presences for insert to authenticated
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris() + 7));
drop policy if exists "presences_modif" on public.presences;
create policy "presences_modif" on public.presences for update to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7))
  with check (public.mon_role() = 'responsable'
              or (public.mon_role() = 'chef' and date between public.jour_paris() - 7 and public.jour_paris() + 7));
drop policy if exists "presences_suppression" on public.presences;
create policy "presences_suppression" on public.presences for delete to authenticated
  using (public.mon_role() = 'responsable'
         or (public.mon_role() = 'chef' and date >= public.jour_paris() - 7));

drop policy if exists "journal_lecture" on public.journal_saisies;
create policy "journal_lecture" on public.journal_saisies for select to authenticated
  using (public.mon_role() = 'responsable');

-- ---------------------------------------------------------------------
-- 4. Temps réel (le tableau de bord se met à jour tout seul)
-- ---------------------------------------------------------------------
do $$ begin
  alter publication supabase_realtime add table public.recoltes, public.saisonniers, public.legumes,
    public.presences, public.tarifs, public.smic;
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------
-- 5. Données de départ : les 17 produits et le premier compte responsable
-- ---------------------------------------------------------------------
insert into public.legumes (nom, nom_pt, mode, ordre, bottes_par_colis)
select * from (values
  ('Radis',          'Rabanete',      'colis', 1, 25),
  ('Oignons blancs', 'Cebola branca', 'colis', 2, 15),
  ('Oignons rouges', 'Cebola roxa',   'colis', 3, 15),
  ('Ciboule',        'Cebolinho',     'colis', 4, 12),
  ('Persil',         'Salsa',         'colis', 5, 40),
  ('Persil scotch',  'Salsa scotch',  'unite', 6, 1),
  ('Épluchage',      'Descasque',     'heure', 7, 1),
  ('Plantation',     'Plantação',     'heure', 8, 1),
  ('Binage',         'Sacha',         'heure', 9, 1),
  ('Chou-fleur',     'Couve-flor',    'heure', 10, 1),
  ('Chou vert',      'Couve verde',   'heure', 11, 1),
  ('Chou blanc',     'Couve branca',  'heure', 12, 1),
  ('Chou rouge',     'Couve roxa',    'heure', 13, 1),
  ('Courgette',      'Curgete',       'heure', 14, 1),
  ('Panais',         'Pastinaca',     'heure', 15, 1),
  ('Céleri branche', 'Aipo',          'heure', 16, 1),
  ('Brocoli',        'Brócolos',      'heure', 17, 1)) v(nom, nom_pt, mode, ordre, bottes_par_colis)
where not exists (select 1 from public.legumes);

-- Premier compte responsable : identifiant « admin »
-- (à créer ensuite dans Authentication > Users, voir le guide)
insert into public.invitations (identifiant, nom, role)
values ('admin', 'Responsable', 'responsable')
on conflict (identifiant) do nothing;

-- ---------------------------------------------------------------------
-- 6. Colis de l'équipe pour les produits à l'heure (maj-12)
-- ---------------------------------------------------------------------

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


-- ---------------------------------------------------------------------
-- 7. Stock de colis en fin de mois (maj-13)
-- ---------------------------------------------------------------------

-- 7a. Dernier jour travaillé d'un mois : le dernier jour, ou le samedi si c'est un dimanche
create or replace function public.dernier_jour_travaille(p_jour date)
returns date language sql immutable set search_path = public as $$
  select case when extract(dow from d) = 0 then d - 1 else d end
    from (select (date_trunc('month', p_jour) + interval '1 month - 1 day')::date as d) x
$$;
grant execute on function public.dernier_jour_travaille(date) to authenticated;

-- 7b. Stock : une ligne par mois et par produit (0 = stock compté, vide)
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

-- 7c. Droits : chef pendant 7 jours après le comptage (jamais à l'avance), responsable toujours,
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

-- 7d. Enregistrement du stock d'un mois : p_date = jour du comptage (dernier jour travaillé),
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

-- 7e. Suppression d'un compte : refusée aussi si la personne a saisi ou corrigé un stock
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

-- 7f. Temps réel : la supervision se met à jour quand le stock est saisi
do $$ begin
  alter publication supabase_realtime add table public.stock_fin_mois;
exception when duplicate_object then null; end $$;

commit;
