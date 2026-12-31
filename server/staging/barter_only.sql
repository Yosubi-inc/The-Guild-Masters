-- Apply only to the dedicated Guild Masters staging database after migration.
begin;

drop policy if exists staging_barter_only on public.postings;
create policy staging_barter_only on public.postings as restrictive
  for insert to authenticated
  with check (is_barter and rank in ('F', 'E') and not tavern_only
    and scrip = 0 and employer_payment_method_id is null and payment_intent_id is null);

revoke insert on public.id_verifications from public, anon, authenticated;
drop policy if exists id_verification_uploads_insert on storage.objects;

-- The legacy paid-quest schedule points to the original external project.
select cron.unschedule(jobid) from cron.job where jobname = 'quest-expire-sweep-daily';

commit;
