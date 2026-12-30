-- Align the operational schema with the application contract.
-- Safe for databases created from migrations 001-019: preserves existing rows.

begin;

-- The initial expansion migration used weight_min/weight_max, while the
-- application and the later operations migration use min_weight/max_weight.
do $$
declare
  has_weight_min boolean;
  has_weight_max boolean;
  has_min_weight boolean;
  has_max_weight boolean;
begin
  select exists(select 1 from information_schema.columns
    where table_schema='public' and table_name='tournament_categories' and column_name='weight_min'),
         exists(select 1 from information_schema.columns
    where table_schema='public' and table_name='tournament_categories' and column_name='weight_max'),
         exists(select 1 from information_schema.columns
    where table_schema='public' and table_name='tournament_categories' and column_name='min_weight'),
         exists(select 1 from information_schema.columns
    where table_schema='public' and table_name='tournament_categories' and column_name='max_weight')
    into has_weight_min,has_weight_max,has_min_weight,has_max_weight;

  if has_weight_min and has_min_weight then
    raise exception 'Both weight_min and min_weight exist; reconcile category weights before applying migration 020';
  elsif has_weight_min then
    alter table public.tournament_categories rename column weight_min to min_weight;
  end if;

  if has_weight_max and has_max_weight then
    raise exception 'Both weight_max and max_weight exist; reconcile category weights before applying migration 020';
  elsif has_weight_max then
    alter table public.tournament_categories rename column weight_max to max_weight;
  end if;
end;
$$;

-- The application stores compact format identifiers. Convert the identifiers
-- introduced by migration 002 and make the accepted values explicit.
alter table public.tournament_categories
  drop constraint if exists tournament_categories_format_check;
alter table public.brackets
  drop constraint if exists brackets_format_check;

update public.tournament_categories
set format = case format
  when 'single-elim' then 'single'
  when 'double-elim' then 'double'
  when 'round-robin' then 'rr'
  else format
end
where format in ('single-elim','double-elim','round-robin');

update public.brackets
set format = case format
  when 'single-elim' then 'single'
  when 'double-elim' then 'double'
  when 'round-robin' then 'rr'
  else format
end
where format in ('single-elim','double-elim','round-robin');

alter table public.tournament_categories
  alter column format set default 'single';
alter table public.brackets
  alter column format set default 'single';

alter table public.tournament_categories
  add constraint tournament_categories_format_app_check
  check (format in ('single','double','rr','groups-playoff'));
alter table public.brackets
  add constraint brackets_format_app_check
  check (format in ('single','double','rr','groups-playoff'));

-- Migration 002 requires brackets.tournament_id. The UI previously omitted it
-- when creating or duplicating a bracket. Keep the relation and backfill older
-- rows through their category before enforcing NOT NULL.
alter table public.brackets
  add column if not exists tournament_id uuid;

update public.brackets b
set tournament_id = c.tournament_id
from public.tournament_categories c
where b.category_id = c.id
  and b.tournament_id is null;

do $$
begin
  if exists(select 1 from public.brackets where tournament_id is null) then
    raise exception 'Some brackets have no tournament_id and no category mapping; reconcile those rows before applying migration 020';
  end if;
end;
$$;

alter table public.brackets
  alter column tournament_id set not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.brackets'::regclass
      and confrelid='public.tournaments'::regclass
      and contype='f'
      and pg_get_constraintdef(oid) ilike '%(tournament_id)%'
  ) then
    alter table public.brackets
      add constraint brackets_tournament_id_fkey
      foreign key (tournament_id) references public.tournaments(id) on delete cascade;
  end if;
end;
$$;

commit;
