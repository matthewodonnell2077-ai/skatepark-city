-- v83: bags, Staten Island items and songs, ultra rides, time trial boards, and tightening who can call what

-- ===== items =====
insert into public.items (id, name, base, supply) values
  ('spc:pack:satchel', 'CAN SATCHEL', 400, 1000),
  ('spc:pack:toolbag', 'TOOL BAG', 1200, 500),
  ('spc:pack:backpack', 'BOMBING BACKPACK', 3000, 150),
  ('spc:wear:top:13', 'KILLER BEE HOODIE (TOP)', 320, 150),
  ('spc:wear:top:14', 'GOOSE DOWN BUBBLE (TOP)', 380, 150),
  ('spc:wear:bot:6', 'KARATE PANTS (BOTTOMS)', 200, 150),
  ('spc:wear:shoe:9', 'KUNG FU SLIPPERS (SHOES)', 160, 150),
  ('spc:wear:hat:10', 'SHAOLIN SKULLY (HEADWEAR)', 180, 150),
  ('spc:song:s_city', 'WELCOME TO SHAOLIN', 60, 500),
  ('spc:song:parkhill', 'KILLA HILL CYPHER', 80, 500),
  ('spc:song:stapleton', 'STAPLETON STEPS', 80, 500),
  ('spc:song:ferry', 'FIVE CENT FERRY', 80, 500),
  ('spc:song:kills', 'LANDFILL CHAMBERS', 80, 500),
  ('spc:song:graveyard', 'RUST ON THE ARTHUR KILL', 80, 500)
on conflict (id) do update set name = excluded.name, base = excluded.base, supply = excluded.supply;

-- ===== rides: Staten Island's shop ride, and one ultra per city (10 ever made, 10,000 coins) =====
insert into public.ride_models (id, name, price, supply) values
  ('scooter-si', 'FERRY KICK', 900, 150),
  ('scooter-bxu', 'MILK CRATE', 10000, 10),
  ('bmx-qbu', '24K FREESTYLER', 10000, 10),
  ('board-bku', 'BANKS SLAB', 10000, 10),
  ('blades-siu', 'KILLA BEEZ', 10000, 10)
on conflict (id) do update set name = excluded.name, price = excluded.price, supply = excluded.supply;

-- ===== boards: time trial boards (<level>_time), and the ultra tier on race boards =====
create or replace function public.submit_score(p_board text, p_initials text, p_score integer, p_grade text, p_assisted boolean) returns bigint
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); lim int; sid bigint; nm text;
begin
  if me is null then raise exception 'sign in first'; end if;
  lim := case
    when p_board ~ '^[a-z0-9]{2,12}$' and p_board <> 'arcade' then 400000
    when p_board ~ '^[a-z0-9]{2,12}_(max|meter|strict|time)$' then 400000
    when p_board = 'arcade' then 200000 else null end;
  if lim is null then raise exception 'unknown board'; end if;
  if p_score < 0 or p_score > lim then raise exception 'score out of range'; end if;
  if (select count(*) from public.scores where user_id = me and created_at > now() - interval '1 minute') >= 5 then raise exception 'slow down'; end if;
  select username into nm from public.profiles where id = me;
  if nm is null then raise exception 'pick a username first'; end if;
  insert into public.scores (board, user_id, initials, score, grade, assisted) values (p_board, me, nm, p_score, p_grade, coalesce(p_assisted, false)) returning id into sid;
  return sid;
end $$;

create or replace function public.submit_race(p_board text, p_cs integer, p_tier text) returns bigint
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); sid bigint; nm text;
begin
  if me is null then raise exception 'sign in first'; end if;
  if p_board !~ '^race[a-z]{2,10}$' then raise exception 'unknown board'; end if;
  if p_cs < 300 or p_cs > 59999 then raise exception 'time out of range'; end if;
  if p_tier not in ('starter', 'common', 'rare', 'legendary', 'ultra') then raise exception 'unknown ride'; end if;
  if (select count(*) from public.scores where user_id = me and created_at > now() - interval '1 minute') >= 5 then raise exception 'slow down'; end if;
  select username into nm from public.profiles where id = me;
  if nm is null then raise exception 'pick a username first'; end if;
  insert into public.scores (board, user_id, initials, score, grade, assisted, ride) values (p_board, me, nm, 60000 - p_cs, null, false, p_tier) returning id into sid;
  return sid;
end $$;

-- ===== security: signed-in riders only, and a fixed search path =====
alter function public._bne_day() set search_path = public;
revoke execute on function public.alerts_take(), public.award(text, int, text), public.coin_status(), public.post_cred(numeric, text),
  public.add_friend(text), public.remove_friend(text), public.my_friends(), public.send_dm(text, text), public.dm_read(text),
  public.submit_score(text, text, integer, text, boolean), public.submit_race(text, integer, text) from public, anon;
grant execute on function public.alerts_take(), public.award(text, int, text), public.coin_status(), public.post_cred(numeric, text),
  public.add_friend(text), public.remove_friend(text), public.my_friends(), public.send_dm(text, text), public.dm_read(text),
  public.submit_score(text, text, integer, text, boolean), public.submit_race(text, integer, text) to authenticated;

-- v83b: look codes grew to 15 characters (extras and body) but the profile check only took 13, so saved looks were silently refused
alter table public.profiles drop constraint if exists profiles_look_check;
alter table public.profiles add constraint profiles_look_check check (look is null or look ~ '^([0-9A-Z]{6}|[0-9A-Z]{13,15})-[A-Z0-9 ]{1,10}$');
