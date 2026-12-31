\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email)
values
  ('aa000000-0000-0000-0000-000000000001', 'poster@example.test'),
  ('aa000000-0000-0000-0000-000000000002', 'taker@example.test'),
  ('aa000000-0000-0000-0000-000000000003', 'steward@example.test');

insert into public.profiles (id, display_name, rank, is_steward)
values ('aa000000-0000-0000-0000-000000000003', 'Steward', 'B', true);

set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select set_config('request.jwt.claim.sub', 'aa000000-0000-0000-0000-000000000001', true);
insert into public.profiles (id, display_name) values (auth.uid(), 'Poster');
insert into public.postings (
  id, chapter_id, employer_id, rank, title, description, type, stats, is_barter, barter_for
) select 'bb000000-0000-0000-0000-000000000001', chapter_id, id, 'F',
  'Carry books', 'Move books to the reading room', 'labor', '{"STR":1}', true, 'Tea'
from public.profiles where id = auth.uid();

select set_config('request.jwt.claim.sub', 'aa000000-0000-0000-0000-000000000003', true);
select public.review_posting('bb000000-0000-0000-0000-000000000001', true);

select set_config('request.jwt.claim.sub', 'aa000000-0000-0000-0000-000000000002', true);
insert into public.profiles (id, display_name) values (auth.uid(), 'Taker');
insert into public.posting_petitions (posting_id, petitioner_id)
values ('bb000000-0000-0000-0000-000000000001', auth.uid());

do $$
begin
  begin
    perform public.seal_barter_quest(
      'bb000000-0000-0000-0000-000000000001', auth.uid()
    );
    raise exception 'Only the poster may seal a quest';
  exception when insufficient_privilege then
    null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'aa000000-0000-0000-0000-000000000001', true);
select public.seal_barter_quest(
  'bb000000-0000-0000-0000-000000000001', 'aa000000-0000-0000-0000-000000000002'
);
select public.complete_barter_quest('bb000000-0000-0000-0000-000000000001', 5);
select public.complete_barter_quest('bb000000-0000-0000-0000-000000000001', 5);

do $$
begin
  if not exists (
    select from public.postings
    where id = 'bb000000-0000-0000-0000-000000000001'
      and status = 'done' and my_rating = 5
  ) or not exists (
    select from public.posting_petitions
    where posting_id = 'bb000000-0000-0000-0000-000000000001'
      and petitioner_id = 'aa000000-0000-0000-0000-000000000002' and status = 'sealed'
  ) or not exists (
    select from public.profiles
    where id = 'aa000000-0000-0000-0000-000000000002'
      and xp = 20 and stats->>'STR' = '6' and scrip = 25
  ) then
    raise exception 'Expected a completed barter quest with one award';
  end if;
end;
$$;

rollback;
