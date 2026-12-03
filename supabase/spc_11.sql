-- spc_11 (v85, 3 Dec 2026)
-- 1. rider name = username (up to 12 characters)
alter table public.profiles drop constraint if exists profiles_name_check;
alter table public.profiles add constraint profiles_name_check check (name ~ '^[A-Z0-9 ]{1,12}$');
alter table public.profiles drop constraint if exists profiles_look_check;
alter table public.profiles add constraint profiles_look_check check (look is null or look ~ '^([0-9A-Z]{6}|[0-9A-Z]{13,15})-[A-Z0-9 ]{1,12}$');

-- 2. progress pay: one-off keys. Level keys have their own caps; cleared levels from older builds are marked paid at 0
create or replace function public.mark_paid(p_keys text[]) returns int
language plpgsql security definer set search_path = public as $$
declare me uuid := public._me(); k text; n int := 0;
begin
  if me is null then return 0; end if;
  foreach k in array coalesce(p_keys, '{}') loop
    if k ~ '^l[cg]:[a-z0-9_:\-]{1,37}$' then insert into public.finds (user_id, key, amount) values (me, k, 0) on conflict do nothing; if found then n := n + 1; end if; end if;
    exit when n >= 400;
  end loop;
  return n;
end $$;
revoke all on function public.mark_paid(text[]) from public, anon;
grant execute on function public.mark_paid(text[]) to authenticated;

-- 3. award: per-kind caps on one-off keys (v85)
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
    pay := least(p_amount, case when p_key like 'pb:%' then 300 when p_key like 'lc:%' then 450 when p_key like 'lg:%' then 150 when p_key like 'dl:%' then 50 else 1000 end);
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

-- 4. Jersey (v85): city exclusives, songs, rides
insert into public.items (id, name, base, supply) values
  ('spc:wear:top:18', 'BRICK CITY HOCKEY JERSEY (TOP)', 380, 150),
  ('spc:wear:top:19', 'BRICK CITY BOMBER (TOP)', 340, 150),
  ('spc:wear:bot:7', 'CAMO OVERALLS (BOTTOMS)', 260, 150),
  ('spc:wear:shoe:11', 'WHEAT WORK BOOTS (SHOES)', 240, 150),
  ('spc:wear:hat:12', 'ILLTOWN SKULLY (HEADWEAR)', 180, 150),
  ('spc:song:j_city', 'DOWN WITH THE BRICKS', 60, 500),
  ('spc:song:newark', 'WHUT? THEE BROAD STREET', 80, 500),
  ('spc:song:illtown', 'ILLTOWN HOORAY', 80, 500),
  ('spc:song:portnewark', 'FUNKY CHILD OF THE PORT', 80, 500),
  ('spc:song:journal', 'FLAVOR ON THE SQUARE', 80, 500),
  ('spc:song:pulaski', 'SKYWAY STREETS', 80, 500),
  ('spc:song:j_100', 'JERSEY’S FINEST', 130, 500)
on conflict (id) do update set name = excluded.name, base = excluded.base, supply = excluded.supply;
insert into public.ride_models (id, name, price, supply) values
  ('bmx-jy', 'BRICK CITY', 900, 150),
  ('board-jyu', 'ILLTOWN', 10000, 10)
on conflict (id) do update set name = excluded.name, price = excluded.price, supply = excluded.supply;
insert into public.items (id, name, base, kind)
select 'spc:ridem:' || m.id, m.name, m.price, 'ridemkt' from public.ride_models m
on conflict (id) do nothing;
