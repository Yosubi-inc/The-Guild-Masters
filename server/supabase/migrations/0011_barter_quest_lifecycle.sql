-- Browser onboarding can set public profile fields. Roles and rewards are
-- assigned by the database and authorized server actions.
revoke insert, update on public.profiles from public, anon, authenticated;
grant insert (id, display_name, age_confirmed) on public.profiles to authenticated;
grant update (display_name, avatar_url, age_confirmed) on public.profiles to authenticated;

drop policy postings_select on public.postings;
create policy postings_select on public.postings for select to authenticated using (
  exists (
    select 1 from public.profiles member
    where member.id = auth.uid() and member.chapter_id = postings.chapter_id
      and (
        postings.status <> 'pendingReview'
        or postings.employer_id = member.id
        or member.is_admin
        or (
          member.is_steward
          and public.rank_index(member.rank) >= 4
          and public.rank_index(postings.rank) < 4
          and public.rank_index(member.rank) > public.rank_index(postings.rank)
        )
      )
  )
);

drop policy postings_insert on public.postings;
create policy postings_insert on public.postings for insert to authenticated with check (
  employer_id = auth.uid()
  and taker_id is null
  and exists (
    select 1 from public.profiles member
    where member.id = auth.uid() and member.chapter_id = postings.chapter_id
  )
);

drop policy posting_petitions_insert on public.posting_petitions;
create policy posting_petitions_insert on public.posting_petitions
for insert to authenticated with check (
  petitioner_id = auth.uid() and status = 'pending' and decided_at is null
  and exists (
    select 1 from public.postings posting
    join public.profiles member on member.id = auth.uid()
    where posting.id = posting_id and posting.chapter_id = member.chapter_id
      and posting.status = 'open' and posting.employer_id <> member.id
      and public.rank_index(posting.rank) <= public.rank_index(member.rank)
      and (not posting.is_barter or (not posting.tavern_only and public.rank_index(posting.rank) < 4))
  )
);

revoke update on public.posting_petitions from public, anon, authenticated;
grant update (status) on public.posting_petitions to authenticated;

create function public.require_open_posting_for_petition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Serialize new petitions with sealing the posting.
  perform 1 from public.postings where id = new.posting_id and status = 'open' for share;
  if not found then
    raise exception 'posting is not open for petitions' using errcode = '22023';
  end if;
  return new;
end;
$$;
revoke execute on function public.require_open_posting_for_petition() from public, anon, authenticated;
create trigger posting_petitions_require_open_posting
  before insert on public.posting_petitions
  for each row execute function public.require_open_posting_for_petition();

create function public.check_barter_reward(p_rank text, p_stats jsonb)
returns void
language plpgsql
set search_path = ''
as $$
declare
  expected_points integer := case p_rank when 'F' then 1 when 'E' then 1
    when 'D' then 2 when 'C' then 2 end;
begin
  if expected_points is null or jsonb_typeof(p_stats) is distinct from 'object' then
    raise exception 'invalid barter quest rank or rewards' using errcode = '22023';
  end if;
  if exists (
    select 1 from jsonb_each(p_stats)
    where key not in ('STR', 'DEX', 'CON', 'INT', 'WIS', 'CHA')
      or value::text !~ '^[1-2]$'
  ) or coalesce((select sum(value::text::integer) from jsonb_each(p_stats)), 0) <> expected_points then
    raise exception 'invalid barter quest stat rewards' using errcode = '22023';
  end if;
end;
$$;
revoke execute on function public.check_barter_reward(text, jsonb) from public, anon, authenticated;

create or replace function public.review_posting(p_posting_id uuid, p_approve boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller public.profiles;
  target public.postings;
  acted_as_steward boolean;
begin
  select * into caller from public.profiles where id = auth.uid();
  select * into target from public.postings where id = p_posting_id for update;

  if caller.id is null or target.id is null
    or caller.chapter_id is distinct from target.chapter_id or caller.id = target.employer_id then
    raise exception 'not authorized to review this posting' using errcode = '42501';
  end if;
  acted_as_steward := caller.is_steward
    and public.rank_index(caller.rank) >= 4
    and public.rank_index(target.rank) < 4
    and public.rank_index(caller.rank) > public.rank_index(target.rank);
  if not (acted_as_steward or caller.is_admin) then
    raise exception 'not authorized to review this posting' using errcode = '42501';
  end if;
  if target.status <> 'pendingReview' or p_approve is null then
    raise exception 'posting is not awaiting a review decision' using errcode = '22023';
  end if;
  if p_approve and target.is_barter then
    perform public.check_barter_reward(target.rank, target.stats);
    if target.tavern_only then
      raise exception 'Tavern check-in is not available for barter quests' using errcode = '22023';
    end if;
  end if;

  update public.postings set status = case when p_approve then 'open' else 'rejected' end
    where id = target.id;
  insert into public.steward_log (actor_id, actor_label, action, target_type, target_id, title)
  values (caller.id, case when acted_as_steward then caller.display_name else 'the Guild Council' end,
    case when p_approve then 'approved' else 'rejected' end, 'posting', target.id, target.title);
end;
$$;
revoke execute on function public.review_posting(uuid, boolean) from public, anon;
grant execute on function public.review_posting(uuid, boolean) to authenticated;

create function public.seal_barter_quest(p_posting_id uuid, p_taker_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  target public.postings;
begin
  select * into target from public.postings where id = p_posting_id for update;
  if auth.uid() is null or target.employer_id is distinct from auth.uid()
    or not exists (
      select 1 from public.profiles where id = auth.uid() and chapter_id = target.chapter_id
    ) then
    raise exception 'only the employer may seal this quest' using errcode = '42501';
  end if;
  if not target.is_barter or target.tavern_only or public.rank_index(target.rank) >= 4 then
    raise exception 'quest is not eligible for barter sealing' using errcode = '22023';
  end if;
  if target.status = 'sealed' and target.taker_id = p_taker_id then
    return;
  end if;
  if target.status <> 'open' or p_taker_id = auth.uid() then
    raise exception 'quest is not open for this taker' using errcode = '22023';
  end if;

  update public.posting_petitions petition set status = 'sealed', decided_at = now()
    from public.profiles taker
    where petition.posting_id = target.id and petition.petitioner_id = p_taker_id
      and petition.status = 'pending' and taker.id = petition.petitioner_id
      and taker.chapter_id = target.chapter_id
      and public.rank_index(taker.rank) >= public.rank_index(target.rank);
  if not found then
    raise exception 'an eligible pending petition is required' using errcode = '22023';
  end if;
  update public.postings set status = 'sealed', taker_id = p_taker_id where id = target.id;
  update public.posting_petitions set status = 'declined', decided_at = now()
    where posting_id = target.id and status = 'pending';
end;
$$;
revoke execute on function public.seal_barter_quest(uuid, uuid) from public, anon;
grant execute on function public.seal_barter_quest(uuid, uuid) to authenticated;

create function public.complete_barter_quest(p_posting_id uuid, p_rating integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  target public.postings;
begin
  select * into target from public.postings where id = p_posting_id for update;
  if auth.uid() is null or target.employer_id is distinct from auth.uid()
    or not exists (
      select 1 from public.profiles where id = auth.uid() and chapter_id = target.chapter_id
    ) then
    raise exception 'only the employer may complete this quest' using errcode = '42501';
  end if;
  if not target.is_barter or p_rating is null or p_rating not between 1 and 5 then
    raise exception 'a barter quest and a rating between 1 and 5 are required' using errcode = '22023';
  end if;
  if target.status = 'done' and target.my_rating = p_rating then
    return;
  end if;
  if target.status <> 'sealed' or not exists (
    select 1 from public.posting_petitions where posting_id = target.id
      and petitioner_id = target.taker_id and status = 'sealed'
  ) then
    raise exception 'quest must be sealed to complete it' using errcode = '22023';
  end if;
  perform public.check_barter_reward(target.rank, target.stats);

  update public.profiles taker
    set xp = taker.xp + case target.rank when 'F' then 20 when 'E' then 35
      when 'D' then 60 when 'C' then 100 end,
    stats = taker.stats || (
      select jsonb_object_agg(reward.key, coalesce((taker.stats->>reward.key)::integer, 0)
        + reward.value::integer)
      from jsonb_each_text(target.stats) reward
    )
    where taker.id = target.taker_id and taker.chapter_id = target.chapter_id;
  if not found then
    raise exception 'quest taker is unavailable' using errcode = '22023';
  end if;

  update public.postings set status = 'done', my_rating = p_rating where id = target.id;
  if p_rating <= 2 and not target.disputed then
    perform public.raise_dispute(target.id, p_rating);
  end if;
end;
$$;
revoke execute on function public.complete_barter_quest(uuid, integer) from public, anon;
grant execute on function public.complete_barter_quest(uuid, integer) to authenticated;
