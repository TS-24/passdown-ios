begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

-- Fixtures: Jordan and Marcus (seeded, Northlake) and Sky on another campus.
insert into public.campuses (id, name, email_domains, time_zone, center_lat, center_lng)
values ('00000000-0000-4000-8000-0000000000b1', 'Southport College', array['southport.edu'], 'America/Chicago', 41.88, -87.63);
insert into public.campus_areas (id, campus_id, name, lat, lng)
values ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-0000000000b1', 'Lakefront', 41.88, -87.62);
insert into auth.users (id, email, email_confirmed_at)
values ('00000000-0000-4000-8000-0000000000a3', 'sky@southport.edu', now());
insert into public.profiles (id, campus_id, first_name, last_initial, verification)
values ('00000000-0000-4000-8000-0000000000a3', '00000000-0000-4000-8000-0000000000b1', 'Sky', 'B', 'student');

create temporary table fixture (jordan uuid, marcus uuid, sky uuid, north_campus uuid, lakefront uuid);
insert into fixture values (
  '33333333-3333-4333-8333-000000000001', '33333333-3333-4333-8333-000000000002',
  '00000000-0000-4000-8000-0000000000a3', '22222222-2222-4222-8222-000000000001',
  '00000000-0000-4000-8000-0000000000c1'
);
grant select on fixture to authenticated;

-- Act as Jordan.
set local role authenticated;
set local request.jwt.claims to '{"sub": "33333333-3333-4333-8333-000000000001", "role": "authenticated"}';

select lives_ok(
  $$select public.create_listing(
      '55555555-5555-4555-8555-000000000001', 'Mini fridge', 'Cold.', 'appliances', 'good',
      array['sell', 'trade', 'bid']::public.exchange_option[], 30,
      now() + interval '6 days', now() + interval '7 days',
      (select north_campus from fixture), array['33333333-3333-4333-8333-000000000001/55555555-5555-4555-8555-000000000001/cover.jpg'])$$,
  'test_create_listing_with_photo'
);

select is(
  (select campus_id || '/' || status || '/' || visibility from public.listings where id = '55555555-5555-4555-8555-000000000001'),
  '11111111-1111-4111-8111-111111111111/active/campus_only',
  'test_campus_status_visibility_set_by_server'
);

select is(
  (select count(*) from public.listing_photos where listing_id = '55555555-5555-4555-8555-000000000001'),
  1::bigint,
  'test_create_listing_stores_photo'
);

select throws_ok(
  $$select public.create_listing(gen_random_uuid(), 'Chair', '', 'furniture', 'good',
      array['sell']::public.exchange_option[], null, null, now() + interval '2 days', (select north_campus from fixture), array[]::text[])$$,
  '23514', null, 'test_sell_requires_price'
);

select throws_ok(
  $$select public.create_listing(gen_random_uuid(), 'Lamp', '', 'decor', 'good',
      array['bid']::public.exchange_option[], null, now() + interval '3 days', now() + interval '2 days', (select north_campus from fixture), array[]::text[])$$,
  '23514', null, 'test_bid_deadline_before_available_until'
);

select throws_ok(
  $$select public.create_listing(gen_random_uuid(), 'Lamp', '', 'decor', 'good',
      array[]::public.exchange_option[], null, null, now() + interval '2 days', (select north_campus from fixture), array[]::text[])$$,
  '23514', null, 'test_options_non_empty'
);

select throws_ok(
  $$select public.create_listing(gen_random_uuid(), 'Lamp', '', 'decor', 'good',
      array['free']::public.exchange_option[], null, null, now() - interval '1 hour', (select north_campus from fixture), array[]::text[])$$,
  'P0001', 'available_until_in_past', 'test_available_until_in_past_rejected'
);

select throws_ok(
  $$select public.create_listing(gen_random_uuid(), 'Lamp', '', 'decor', 'good',
      array['free']::public.exchange_option[], null, null, now() + interval '2 days', (select lakefront from fixture), array[]::text[])$$,
  'P0001', 'pickup_area_not_on_campus', 'test_pickup_area_on_own_campus'
);

select throws_ok(
  $$insert into public.listings (owner_id, campus_id, title, category, condition, options, available_until, pickup_area_id)
    values ((select marcus from fixture), '11111111-1111-4111-8111-111111111111', 'Fake', 'other', 'good',
            array['free']::public.exchange_option[], now() + interval '1 day', (select north_campus from fixture))$$,
  '42501', null, 'test_cannot_insert_listing_directly'
);

-- Act as Marcus (same campus): can read, can't update.
set local request.jwt.claims to '{"sub": "33333333-3333-4333-8333-000000000002", "role": "authenticated"}';

select is(
  (select count(*) from public.listings where id = '55555555-5555-4555-8555-000000000001'),
  1::bigint,
  'test_same_campus_reads_active_listing'
);

select throws_ok(
  $$select public.update_listing('55555555-5555-4555-8555-000000000001', 'Hacked', '', 'appliances', 'good',
      array['free']::public.exchange_option[], null, null, now() + interval '2 days', (select north_campus from fixture), null)$$,
  'P0001', 'not_listing_owner', 'test_only_owner_updates'
);

select throws_ok(
  $$update public.listings set title = 'Hacked' where id = '55555555-5555-4555-8555-000000000001'$$,
  '42501', null, 'test_no_direct_updates'
);

-- Act as Sky (other campus): can't read.
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-0000000000a3", "role": "authenticated"}';

select is(
  (select count(*) from public.listings where id = '55555555-5555-4555-8555-000000000001'),
  0::bigint,
  'test_other_campus_cannot_read'
);

-- Back to Jordan: own update works, status stays server-controlled.
set local request.jwt.claims to '{"sub": "33333333-3333-4333-8333-000000000001", "role": "authenticated"}';

select throws_ok(
  $$update public.listings set status = 'passed_down' where id = '55555555-5555-4555-8555-000000000001'$$,
  '42501', null, 'test_status_not_client_updatable'
);

select is(
  (select title || '/' || coalesce(price_dollars::text, 'none') from public.update_listing(
      '55555555-5555-4555-8555-000000000001', 'Mini fridge (3.1 cu ft)', 'Cold.', 'appliances', 'good',
      array['free']::public.exchange_option[], null, null, now() + interval '7 days', (select north_campus from fixture), null)),
  'Mini fridge (3.1 cu ft)/none',
  'test_owner_updates_via_rpc'
);

select throws_ok(
  $$select public.create_listing(gen_random_uuid(), 'Lamp', '', 'decor', 'good',
      array['free']::public.exchange_option[], null, null, now() + interval '2 days', (select north_campus from fixture),
      array['33333333-3333-4333-8333-000000000002/x/cover.jpg'])$$,
  'P0001', 'invalid_photo_path', 'test_photo_paths_must_be_own_folder'
);

reset role;

select * from finish();
rollback;
