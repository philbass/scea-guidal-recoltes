-- =====================================================================
--  SCEA Guidal · Mise à jour 11 : saisie par anticipation
--  À exécuter UNE SEULE FOIS dans Supabase > SQL Editor > New query > Run.
--  (Peut être relancé sans risque.)
--
--  Permet de saisir une demi-journée à l'avance (par exemple pour le
--  lendemain), jusqu'à 7 jours après aujourd'hui (heure de Paris) :
--    - chef d'équipe : de 7 jours avant à 7 jours après aujourd'hui ;
--    - responsable : tout le passé, et jusqu'à 7 jours après aujourd'hui.
--  Les contrôles habituels restent (horaires obligatoires, pas de quantité
--  négative…). Le superviseur ne peut toujours rien écrire.
--
--  N'efface rien. L'app fonctionne avant et après (sans ce fichier, une
--  saisie à une date future affiche un message de mise à jour).
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Chef d'équipe : saisie de J-7 à J+7 (heure de Paris)
--    (lecture, correction et effacement : inchangés, ils couvrent déjà
--     tout ce qui est à partir de J-7, donc aussi les jours à venir)
-- ---------------------------------------------------------------------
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

-- ---------------------------------------------------------------------
-- 2. Contrôle de la date dans enregistrer_demi_journee :
--    refus au-delà de 7 jours à l'avance (au lieu de « pas de date future »)
--    Le reste de la fonction est identique à maj-06.
-- ---------------------------------------------------------------------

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

revoke all on function public.enregistrer_demi_journee(date, bigint, text, text, text, boolean, jsonb) from public, anon;
grant execute on function public.enregistrer_demi_journee(date, bigint, text, text, text, boolean, jsonb) to authenticated;

commit;
