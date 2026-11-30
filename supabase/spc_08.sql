-- v82: Brooklyn items (city exclusives, songs) and the Cyclone skates
insert into public.items (id, name, base, supply) values
  ('spc:wear:top:11', 'COOGEE SWEATER (TOP)', 360, 150),
  ('spc:wear:top:12', 'CARPENTER WORK JACKET (TOP)', 300, 150),
  ('spc:wear:bot:5', 'CAMO FATIGUES (BOTTOMS)', 240, 150),
  ('spc:wear:shoe:8', 'SUEDE CLYDEZ (SHOES)', 220, 150),
  ('spc:wear:hat:9', 'WAVE CAP (HEADWEAR)', 180, 150),
  ('spc:wear:acc:4', 'CUBAN LINK (EXTRAS)', 420, 150),
  ('spc:song:b_city', 'BOOT CAMP ON ATLANTIC', 60, 500),
  ('spc:song:marcy', 'SKI TRIP THROUGH MARCY', 80, 500),
  ('spc:song:bedstuy', 'EASY ON THE STOOP', 80, 500),
  ('spc:song:fulton', 'STET ON FULTON', 80, 500),
  ('spc:song:bville', 'HOW ABOUT SOME BROWNSVILLE', 80, 500),
  ('spc:song:gowanus', 'SCRATCHING THE CANAL', 80, 500),
  ('spc:song:flatbush', 'MADE IT ON FLATBUSH', 80, 500),
  ('spc:song:banks', 'BROOKLYN’S FINEST LEDGES', 80, 500),
  ('spc:song:coney', 'COME CLEAN ON THE BOARDWALK', 80, 500),
  ('spc:song:b_100', 'MISTER SEE THE WHOLE BORO', 130, 500)
on conflict (id) do update set name = excluded.name, base = excluded.base, supply = excluded.supply;
insert into public.ride_models (id, name, price, supply) values ('blades-bk', 'CYCLONE', 900, 150) on conflict (id) do update set name = excluded.name;
