-- spc_13 (v87, 8 Dec 2026): Philadelphia. City exclusives, songs, rides. Song names renamed in v86 brought into line.
insert into public.items (id, name, base, supply) values
  ('spc:wear:top:20', 'KELLY GREEN PULLOVER (TOP)', 360, 150),
  ('spc:wear:top:21', 'BOXING GYM HOODIE (TOP)', 280, 150),
  ('spc:wear:top:22', 'LONG WHITE TEE (TOP)', 200, 150),
  ('spc:wear:bot:8', 'GREY SWEATS (BOTTOMS)', 220, 150),
  ('spc:wear:hat:13', 'WOOL KUFI (HEADWEAR)', 180, 150),
  ('spc:song:p_city', 'SUMMERTIME ON THE SCHUYLKILL', 60, 500),
  ('spc:song:southst', 'THE NEXT MOVEMENT ON SOUTH', 80, 500),
  ('spc:song:fiftysecond', 'SATURDAY NIGHT ON 52ND', 80, 500),
  ('spc:song:brewery', 'GREATEST WALL ALIVE', 80, 500),
  ('spc:song:fdr', 'RUGGED UNDER I-95', 80, 500),
  ('spc:song:broadst', 'MY PART OF BROAD', 80, 500),
  ('spc:song:lovepark', 'WHERE’S THE PARTY AT, LOVE PARK', 80, 500),
  ('spc:song:p_100', 'TO THE BEAT, PHILLY', 130, 500)
on conflict (id) do update set name = excluded.name, base = excluded.base, supply = excluded.supply;
update public.items set name = 'THE MESSAGE ON THE ROOFTOPS' where id = 'spc:song:xbx';
update public.items set name = 'BOOTS ON ATLANTIC' where id = 'spc:song:b_city';
update public.items set name = 'ALL THAT JAZZ ON FULTON' where id = 'spc:song:fulton';
update public.items set name = 'U.N.I.T.Y. ON THE SQUARE' where id = 'spc:song:journal';
insert into public.ride_models (id, name, price, supply) values
  ('board-ph', 'LOVE PARK', 900, 150),
  ('scooter-phu', 'BROAD STREET', 10000, 10)
on conflict (id) do update set name = excluded.name, price = excluded.price, supply = excluded.supply;
insert into public.items (id, name, base, kind)
select 'spc:ridem:' || m.id, m.name, m.price, 'ridemkt' from public.ride_models m
on conflict (id) do nothing;
