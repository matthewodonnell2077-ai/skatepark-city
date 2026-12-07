-- v86: crewmates can finish and upgrade each other's pieces (bigger designs only), and every writer picks their own main colour
alter table public.spots add column if not exists col text;

drop function if exists public.paint_spot(text, text, text, text);
create or replace function public.paint_spot(p_spot text, p_type text, p_paint text, p_name text default null, p_col text default null)
returns void language plpgsql security definer set search_path to 'public' as $function$
declare me uuid := public._me(); nm text; cid uuid; ccol text; cur public.spots; pts numeric; old_pts numeric := 0; rk_new int; rk_old int; col text;
begin
  if me is null then raise exception 'sign in first'; end if;
  rk_new := array_position(array['tag','throw','bomb','piece','burner'], p_type);
  if rk_new is null then raise exception 'unknown design'; end if;
  col := case when p_col ~ '^#[0-9a-fA-F]{6}$' then lower(p_col) else null end;
  select c.id, c.name, c.col into cid, nm, ccol from public.crew_members m join public.crews c on c.id = m.crew_id where m.user_id = me;
  select * into cur from public.spots where id = p_spot;
  rk_old := array_position(array['tag','throw','bomb','piece','burner'], cur.type);
  -- a crewmate's wall: you can only make it bigger, never smaller or the same
  if cid is not null and cur.crew_id = cid and cur.uid is distinct from me and coalesce(rk_old, 0) >= rk_new then raise exception 'only a bigger design upgrades a crewmate''s piece'; end if;
  if cid is null then
    nm := nullif(upper(regexp_replace(coalesce(p_name, ''), '[^A-Za-z0-9]', '', 'g')), '');
    if nm is null or length(nm) < 2 then select coalesce(username, name, 'RIDER') into nm from public.profiles where id = me; end if;
    nm := left(coalesce(nm, 'RIDER'), 5);
  end if;
  insert into public.spots (id, uid, name, type, paint, at, crew_id, crew_col, col) values (p_spot, me, nm, p_type, p_paint, now(), cid, ccol, col)
    on conflict (id) do update set uid = excluded.uid, name = excluded.name, type = excluded.type, paint = excluded.paint, at = now(), crew_id = excluded.crew_id, crew_col = excluded.crew_col, col = excluded.col;
  if cid is not null then
    pts := case p_type when 'tag' then 0.5 when 'throw' then 1 when 'bomb' then 2 when 'piece' then 3 else 6 end * case when p_spot ~ '^(h|q.*h$)' then 3 else 1 end;
    -- upgrading the crew's own wall only adds the difference to the pot
    if cur.crew_id = cid then old_pts := case cur.type when 'tag' then 0.5 when 'throw' then 1 when 'bomb' then 2 when 'piece' then 3 when 'burner' then 6 else 0 end * case when p_spot ~ '^(h|q.*h$)' then 3 else 1 end; end if;
    if pts - old_pts > 0 then insert into public.crew_paints (crew_id, user_id, pts) values (cid, me, pts - old_pts); end if;
  end if;
end $function$;
grant execute on function public.paint_spot(text, text, text, text, text) to authenticated;
revoke all on function public.paint_spot(text, text, text, text, text) from public, anon;
