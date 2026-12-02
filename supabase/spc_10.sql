-- v84: Long Island items, songs and rides; score boards cap at 3,000,000 (time trial stays 400,000)
insert into public.items (id, name, base, supply) values
  ('spc:wear:top:16', 'TROOPER JACKET (TOP)', 360, 150),
  ('spc:wear:top:17', 'CAMPUS CREWNECK (TOP)', 240, 150),
  ('spc:wear:shoe:10', 'BRIT WALKERS (SHOES)', 240, 150),
  ('spc:wear:hat:11', 'DAISY BUCKET (HEADWEAR)', 200, 150),
  ('spc:wear:acc:5', 'AFRICA MEDALLION (EXTRAS)', 380, 150),
  ('spc:song:l_city', 'SIRENS OVER STRONG ISLAND', 60, 500),
  ('spc:song:hempstead', 'BASEMENT AT THE COLLEGE STATION', 80, 500),
  ('spc:song:roosevelt', 'ROOSEVELT NOISE', 80, 500),
  ('spc:song:wyandanch', 'PAID IN WYANDANCH', 80, 500),
  ('spc:song:brentwood', 'STRICTLY BRENTWOOD', 80, 500),
  ('spc:song:amityville', 'DAISIES IN AMITYVILLE', 80, 500),
  ('spc:song:jonesbeach', 'NOISE ON THE BOARDWALK', 80, 500),
  ('spc:song:l_100', 'JUST A BEATBOX ON THE BEACH', 130, 500)
on conflict (id) do update set name = excluded.name, base = excluded.base, supply = excluded.supply;
insert into public.ride_models (id, name, price, supply) values
  ('board-li', 'JONES BEACH', 900, 150),
  ('bmx-liu', 'STRONG ISLAND', 10000, 10)
on conflict (id) do update set name = excluded.name, price = excluded.price, supply = excluded.supply;

-- applied separately as spc_10_score_caps: submit_score caps boards at 3,000,000 (was 400,000, which refused real Combo Meter scores); _time boards stay at 400,000

-- spc_10b: every ride model needs its price item, or buy_ride fails on the trades foreign key (city and ultra rides could never be bought)
insert into public.items (id, name, base, kind)
select 'spc:ridem:' || m.id, m.name, m.price, 'ridemkt' from public.ride_models m
on conflict (id) do nothing;
