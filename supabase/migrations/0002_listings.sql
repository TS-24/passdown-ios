-- Listings with one or more ways to get them (Free, Sell, Trade, Bid), their photos, and photo storage.

create type public.listing_category as enum ('appliances', 'furniture', 'storage', 'textbooks', 'electronics', 'decor', 'other');
create type public.listing_condition as enum ('like_new', 'good', 'fair');
create type public.exchange_option as enum ('free', 'sell', 'trade', 'bid');
create type public.listing_visibility as enum ('campus_only', 'campus_plus_community');
create type public.listing_status as enum ('active', 'reserved', 'passed_down', 'withdrawn');

-- The CHECKs mirror ListingValidator on the client.
create table public.listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  campus_id uuid not null references public.campuses (id),
  title text not null check (char_length(btrim(title)) between 1 and 80),
  description text not null default '' check (char_length(description) <= 1000),
  category public.listing_category not null,
  condition public.listing_condition not null,
  options public.exchange_option[] not null check (cardinality(options) > 0),
  price_dollars int check (price_dollars between 1 and 10000),
  bid_deadline timestamptz,
  available_until timestamptz not null,
  pickup_area_id uuid not null references public.campus_areas (id),
  -- Only campus_only is writable until community access ships.
  visibility public.listing_visibility not null default 'campus_only',
  status public.listing_status not null default 'active',
  created_at timestamptz not null default now(),
  constraint listings_sell_requires_price check (('sell' = any (options)) = (price_dollars is not null)),
  constraint listings_bid_requires_deadline check (('bid' = any (options)) = (bid_deadline is not null)),
  constraint listings_bid_deadline_before_available_until check (bid_deadline < available_until)
);

create index listings_owner_id_idx on public.listings (owner_id, created_at desc);
create index listings_campus_feed_idx on public.listings (campus_id, status, created_at desc);

create table public.listing_photos (
  listing_id uuid not null references public.listings (id) on delete cascade,
  storage_path text not null,
  position int not null default 0,
  primary key (listing_id, position)
);

-- Rules that CHECK can't express: deadlines relative to now, and the pickup area's campus.
create function public.validate_listing()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.options := array(select distinct option from unnest(new.options) as option order by option);
  if (tg_op = 'INSERT' or new.available_until is distinct from old.available_until)
     and new.available_until <= now() then
    raise exception 'available_until_in_past' using errcode = 'P0001';
  end if;
  if new.bid_deadline is not null
     and (tg_op = 'INSERT' or new.bid_deadline is distinct from old.bid_deadline)
     and new.bid_deadline <= now() then
    raise exception 'bid_deadline_in_past' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.campus_areas a where a.id = new.pickup_area_id and a.campus_id = new.campus_id
  ) then
    raise exception 'pickup_area_not_on_campus' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger validate_listing
  before insert or update on public.listings
  for each row execute function public.validate_listing();

-- Photo paths must live in the caller's own storage folder: <user id>/<listing id>/<file>.
create function public.assert_own_photo_paths(photo_paths text[])
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if exists (select 1 from unnest(photo_paths) as path where path not like auth.uid()::text || '/%') then
    raise exception 'invalid_photo_path' using errcode = 'P0001';
  end if;
end;
$$;

create function public.replace_listing_photos(listing_id uuid, photo_paths text[])
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.listing_photos p where p.listing_id = replace_listing_photos.listing_id;
  insert into public.listing_photos (listing_id, storage_path, position)
  select replace_listing_photos.listing_id, path, (ordinality - 1)::int
  from unnest(photo_paths) with ordinality as path;
$$;

-- Creates a listing and its photos in one transaction. Owner and campus come from the caller.
create function public.create_listing(
  id uuid, title text, description text, category public.listing_category, condition public.listing_condition,
  options public.exchange_option[], price_dollars int, bid_deadline timestamptz, available_until timestamptz,
  pickup_area_id uuid, photo_paths text[]
)
returns public.listings
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_variable
declare
  caller_role public.profile_role;
  result public.listings;
begin
  select p.role into caller_role from public.profiles p where p.id = auth.uid();
  if caller_role is distinct from 'student' then
    raise exception 'students_only' using errcode = 'P0001';
  end if;
  perform public.assert_own_photo_paths(photo_paths);

  insert into public.listings as l (id, owner_id, campus_id, title, description, category, condition, options,
                                    price_dollars, bid_deadline, available_until, pickup_area_id)
  values (id, auth.uid(), public.current_campus_id(), btrim(title), description, category, condition, options,
          price_dollars, bid_deadline, available_until, pickup_area_id)
  returning l.* into result;

  perform public.replace_listing_photos(id, photo_paths);
  return result;
end;
$$;

-- Edits an active listing the caller owns. Passing null photo_paths keeps the current photos.
create function public.update_listing(
  id uuid, title text, description text, category public.listing_category, condition public.listing_condition,
  options public.exchange_option[], price_dollars int, bid_deadline timestamptz, available_until timestamptz,
  pickup_area_id uuid, photo_paths text[]
)
returns public.listings
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_variable
declare
  current_listing public.listings;
  result public.listings;
begin
  select * into current_listing from public.listings l where l.id = id for update;
  if current_listing.owner_id is distinct from auth.uid() then
    raise exception 'not_listing_owner' using errcode = 'P0001';
  end if;
  if current_listing.status <> 'active' then
    raise exception 'listing_not_editable' using errcode = 'P0001';
  end if;
  if photo_paths is not null then
    perform public.assert_own_photo_paths(photo_paths);
  end if;

  update public.listings l
  set title = btrim(title), description = description, category = category, condition = condition,
      options = options, price_dollars = price_dollars, bid_deadline = bid_deadline,
      available_until = available_until, pickup_area_id = pickup_area_id
  where l.id = id
  returning l.* into result;

  if photo_paths is not null then
    perform public.replace_listing_photos(id, photo_paths);
  end if;
  return result;
end;
$$;

-- Access rules ---------------------------------------------------------------

alter table public.listings enable row level security;
alter table public.listing_photos enable row level security;

-- Every write goes through the RPCs above; clients only read.
revoke all on public.listings, public.listing_photos from anon, authenticated;
grant select on public.listings, public.listing_photos to authenticated;

create policy "Students read active listings on their campus, and their own"
  on public.listings for select to authenticated
  using (
    owner_id = (select auth.uid())
    or (campus_id = (select public.current_campus_id()) and status = 'active')
  );

create policy "Photos are visible with their listing"
  on public.listing_photos for select to authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id));

revoke execute on function public.create_listing, public.update_listing from public, anon;
grant execute on function public.create_listing, public.update_listing to authenticated;
revoke execute on function public.replace_listing_photos, public.validate_listing from public, anon, authenticated;

-- Photo storage: private bucket, owner-write into <user id>/..., campus-read.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listing-photos', 'listing-photos', false, 10485760, array['image/jpeg']);

create policy "Students upload listing photos to their own folder"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'listing-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "Students replace their own listing photos"
  on storage.objects for update to authenticated
  using (bucket_id = 'listing-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "Students delete their own listing photos"
  on storage.objects for delete to authenticated
  using (bucket_id = 'listing-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "Campus members read listing photos"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'listing-photos'
    and exists (
      select 1 from public.profiles p
      where p.id::text = (storage.foldername(name))[1]
        and p.campus_id = (select public.current_campus_id())
    )
  );
