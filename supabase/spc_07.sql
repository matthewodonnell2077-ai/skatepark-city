-- v81: city exclusive rides
insert into public.ride_models (id, name, price, supply) values ('bmx-bx', 'BOOGIE DOWN', 900, 150), ('board-qb', 'BRIDGE KING', 900, 150) on conflict (id) do update set name = excluded.name;
