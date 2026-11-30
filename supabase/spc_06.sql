-- v81: alerts, coin limits, one-off finds, friends, DMs, cred board by account

-- ===== alerts (leaderboard drops, walls gone over, friend requests) =====
create table if not exists public.alerts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null, data jsonb not null default '{}'::jsonb,
  at timestamptz not null default now(), seen boolean not null default false
);
create index if not exists alerts_user_unseen on public.alerts (user_id) where not seen;
alter table public.alerts enable row level security;
drop policy if exists alerts_own on public.alerts;
create policy alerts_own on public.alerts for select using (user_id = auth.uid());

create or replace function public.alerts_take() returns setof public.alerts
language plpgsql security definer set search_path = public as $$
begin
  return query update public.alerts set seen = true where user_id = auth.uid() and not seen returning *;
end $$;

-- who drops off a board when a new score lands: lost #1, knocked out of the top 10
create or replace function public._score_alerts() returns trigger
language plpgsql security definer set search_path = public as $$
declare top1_before uuid; top1_after uuid; r record;
begin
  select user_id into top1_before from public.scores where board = new.board and id <> new.id order by score desc, id asc limit 1;
  select user_id into top1_after from public.scores where board = new.board order by score desc, id asc limit 1;
  if top1_before is not null and top1_before <> new.user_id and top1_after is distinct from top1_before then
    insert into public.alerts (user_id, kind, data) values (top1_before, 'lb1', jsonb_build_object('board', new.board, 'by', new.initials));
  end if;
  for r in
    select distinct b.user_id from (select user_id from public.scores where board = new.board and id <> new.id order by score desc, id asc limit 10) b
    where b.user_id <> new.user_id
      and b.user_id not in (select user_id from public.scores where board = new.board order by score desc, id asc limit 10)
  loop
    insert into public.alerts (user_id, kind, data) values (r.user_id, 'lbout', jsonb_build_object('board', new.board, 'by', new.initials));
  end loop;
  return null;
end $$;
drop trigger if exists scores_alerts on public.scores;
create trigger scores_alerts after insert on public.scores for each row execute function public._score_alerts();

-- someone went over your wall (the game only shows these while you're online)
create or replace function public._spot_alerts() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.uid is not null and new.uid is distinct from old.uid then
    insert into public.alerts (user_id, kind, data) values (old.uid, 'over', jsonb_build_object('spot', new.id, 'by', new.name, 'type', old.type));
  end if;
  return null;
end $$;
drop trigger if exists spots_alerts on public.spots;
create trigger spots_alerts after update on public.spots for each row execute function public._spot_alerts();

-- ===== coins: one-off finds paid once and uncapped; repeatable earnings capped per day (Brisbane) and per minute =====
create table if not exists public.finds (
  user_id uuid not null references auth.users(id) on delete cascade, key text not null, amount int not null, at timestamptz not null default now(),
  primary key (user_id, key)
);
alter table public.finds enable row level security;
create table if not exists public.coin_log (
  id bigint generated always as identity primary key, user_id uuid not null, reason text not null, amount int not null, at timestamptz not null default now()
);
create index if not exists coin_log_user_at on public.coin_log (user_id, at);
alter table public.coin_log enable row level security;

create or replace function public._bne_day() returns date language sql stable as $$ select (now() at time zone 'Australia/Brisbane')::date $$;

create or replace function public.award(p_reason text, p_amount int, p_key text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); cap int; daily int := 15000; perMin int := 2000; p public.profiles; minute int; pay int; lim text := null;
begin
  if me is null then raise exception 'sign in first'; end if;
  p_amount := greatest(coalesce(p_amount, 0), 0);
  select * into p from public.profiles where id = me for update;
  if p.earned_day is distinct from public._bne_day() then p.earned_today := 0; end if;
  if p_reason = 'find' then
    if p_key is null or p_key !~ '^[a-z0-9_:\-]{2,40}$' then raise exception 'bad find'; end if;
    pay := least(p_amount, 1000);
    insert into public.finds (user_id, key, amount) values (me, p_key, pay) on conflict do nothing;
    if not found then return jsonb_build_object('coins', p.coins, 'paid', 0, 'today', p.earned_today, 'limit', 'already'); end if;
    update public.profiles set coins = coins + pay where id = me returning coins into cap;
    insert into public.coin_log (user_id, reason, amount) values (me, 'find', pay);
    return jsonb_build_object('coins', cap, 'paid', pay, 'today', p.earned_today, 'limit', null);
  end if;
  cap := case p_reason when 'level' then 1500 when 'gameover' then 600 when 'mode' then 600 when 'bet' then 2000
    when 'arcade' then 400 when 'online' then 25 when 'pass-and-play' then 5 else 0 end;
  select coalesce(sum(amount), 0) into minute from public.coin_log where user_id = me and reason <> 'find' and at > now() - interval '1 minute';
  pay := least(p_amount, cap);
  if pay > daily - p.earned_today then pay := greatest(daily - p.earned_today, 0); lim := 'daily'; end if;
  if pay > perMin - minute then pay := greatest(perMin - minute, 0); lim := coalesce(lim, 'minute'); end if;
  update public.profiles set coins = coins + pay, earned_today = p.earned_today + pay, earned_day = public._bne_day() where id = me returning coins into cap;
  if pay > 0 then insert into public.coin_log (user_id, reason, amount) values (me, p_reason, pay); end if;
  return jsonb_build_object('coins', cap, 'paid', pay, 'today', p.earned_today + pay, 'limit', lim);
end $$;

-- older builds still call award_coins
create or replace function public.award_coins(p_reason text, p_amount integer) returns integer
language plpgsql security definer set search_path = public as $$
begin return (public.award(p_reason, p_amount, null)->>'coins')::int; end $$;

create or replace function public.coin_status() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('today', case when earned_day = public._bne_day() then earned_today else 0 end, 'daily', 15000,
    'finds', coalesce((select jsonb_agg(key) from public.finds where user_id = public._me()), '[]'::jsonb))
  from public.profiles where id = public._me();
$$;

-- ===== cred board: one row per account, labelled with your current writer name =====
create or replace function public.post_cred(p_cred numeric, p_name text) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); nm text;
begin
  if me is null then raise exception 'sign in first'; end if;
  nm := nullif(left(upper(regexp_replace(coalesce(p_name, ''), '[^A-Za-z0-9]', '', 'g')), 5), '');
  if nm is null or length(nm) < 2 then select coalesce(username, name, 'RIDER') into nm from public.profiles where id = me; end if;
  insert into public.cred_board (user_id, name, cred, at) values (me, coalesce(nm, 'RIDER'), greatest(0, least(p_cred, 999999)), now())
    on conflict (user_id) do update set name = excluded.name, cred = excluded.cred, at = now();
end $$;

-- ===== friends: you add them, they add you back, then you're friends =====
create table if not exists public.friends (
  user_id uuid not null references auth.users(id) on delete cascade,
  friend_id uuid not null references auth.users(id) on delete cascade,
  at timestamptz not null default now(), primary key (user_id, friend_id), check (user_id <> friend_id)
);
alter table public.friends enable row level security;
drop policy if exists friends_mine on public.friends;
create policy friends_mine on public.friends for select using (user_id = auth.uid() or friend_id = auth.uid());

create or replace function public.add_friend(p_name text) returns text
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); them uuid; nm text; mynm text;
begin
  if me is null then raise exception 'sign in first'; end if;
  select id, username into them, nm from public.profiles where lower(username) = lower(p_name);
  if them is null then raise exception 'no rider by that name'; end if;
  if them = me then raise exception 'that''s you'; end if;
  if (select count(*) from public.friends where user_id = me) >= 200 then raise exception 'friend list full'; end if;
  insert into public.friends (user_id, friend_id) values (me, them) on conflict do nothing;
  if not found then return 'already'; end if;
  select username into mynm from public.profiles where id = me;
  if exists (select 1 from public.friends where user_id = them and friend_id = me) then
    insert into public.alerts (user_id, kind, data) values (them, 'friend_ok', jsonb_build_object('by', mynm));
    return 'friends';
  end if;
  insert into public.alerts (user_id, kind, data) values (them, 'friend_req', jsonb_build_object('by', mynm));
  return 'requested';
end $$;

create or replace function public.remove_friend(p_name text) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); them uuid;
begin
  select id into them from public.profiles where lower(username) = lower(p_name);
  delete from public.friends where (user_id = me and friend_id = them) or (user_id = them and friend_id = me);
end $$;

-- friends (both added), requests in (they added you) and requests out (you added them)
create or replace function public.my_friends() returns table (name text, state text)
language sql stable security definer set search_path = public as $$
  select p.username, case when o.user_id is not null then 'friend' else 'out' end
    from public.friends f join public.profiles p on p.id = f.friend_id
    left join public.friends o on o.user_id = f.friend_id and o.friend_id = f.user_id
    where f.user_id = public._me()
  union all
  select p.username, 'in' from public.friends f join public.profiles p on p.id = f.user_id
    where f.friend_id = public._me() and not exists (select 1 from public.friends o where o.user_id = public._me() and o.friend_id = f.user_id);
$$;

-- ===== direct messages, friends only =====
create table if not exists public.dms (
  id bigint generated always as identity primary key,
  from_id uuid not null references auth.users(id) on delete cascade, to_id uuid not null references auth.users(id) on delete cascade,
  from_name text not null, to_name text not null, body text not null, at timestamptz not null default now(), read boolean not null default false
);
create index if not exists dms_to on public.dms (to_id, at desc);
create index if not exists dms_from on public.dms (from_id, at desc);
alter table public.dms enable row level security;
drop policy if exists dms_mine on public.dms;
create policy dms_mine on public.dms for select using (from_id = auth.uid() or to_id = auth.uid());

create or replace function public.send_dm(p_to text, p_body text) returns bigint
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); them uuid; tn text; mn text; b text; nid bigint;
begin
  if me is null then raise exception 'sign in first'; end if;
  select id, username into them, tn from public.profiles where lower(username) = lower(p_to);
  if them is null then raise exception 'no rider by that name'; end if;
  if not (exists (select 1 from public.friends where user_id = me and friend_id = them) and exists (select 1 from public.friends where user_id = them and friend_id = me)) then
    raise exception 'friends only'; end if;
  b := left(btrim(coalesce(p_body, '')), 120); if b = '' then raise exception 'empty'; end if;
  if (select count(*) from public.dms where from_id = me and at > now() - interval '1 minute') >= 20 then raise exception 'slow down'; end if;
  select username into mn from public.profiles where id = me;
  insert into public.dms (from_id, to_id, from_name, to_name, body) values (me, them, mn, tn, b) returning id into nid;
  return nid;
end $$;

create or replace function public.dm_read(p_from text) returns void
language sql security definer set search_path = public as $$
  update public.dms set read = true where to_id = public._me() and from_id = (select id from public.profiles where lower(username) = lower(p_from)) and not read;
$$;

-- live: alerts and DMs arrive the moment they're written
do $$ begin
  begin alter publication supabase_realtime add table public.alerts; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.dms; exception when duplicate_object then null; end;
end $$;

grant execute on function public.alerts_take(), public.award(text, int, text), public.coin_status(), public.post_cred(numeric, text),
  public.add_friend(text), public.remove_friend(text), public.my_friends(), public.send_dm(text, text), public.dm_read(text) to authenticated;
revoke execute on function public._score_alerts(), public._spot_alerts() from public, anon, authenticated;
