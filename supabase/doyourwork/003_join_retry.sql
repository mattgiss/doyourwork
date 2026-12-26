-- DOYOURWORK relay: a phone can use its own join code again (docs/design/encrypted-relay-join.md).
--
-- Run once in the DOYOURWORK project's SQL Editor, after 001_relay.sql and 002_push.sql.
-- Tests: tests/003_join_retry_test.sql.
--
-- The job: when I scan the family's code and the connection drops before the answer comes back,
-- I want to scan the same code again, so I can finish joining without asking for a new one.
--
-- Before this, the first scan added the phone and used up the code, but the phone never heard. Its
-- next scan of that code said "already used". Now that scan says yes, if the phone is already in
-- the family and the code hasn't expired.
--
-- Nothing new is let in: a used code still never adds a phone. It only answers "yes, you're in" to
-- one that already is. So a phone that was removed can't come back with it, and neither can anyone
-- who photographed it. Codes still last 10 minutes, and making a new one still clears the used ones.
--
-- Same name, arguments and answer (true or false), so the apps need no update. `create or replace`
-- keeps who may call it. To undo, run it again with join_household's body from 001_relay.sql.

create or replace function public.join_household(p_household uuid, p_token bytea) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
    hit public.join_tokens;
begin
    if auth.uid() is null then raise exception 'not signed in' using errcode = '28000'; end if;
    -- The lock makes a second scan wait for the first to finish, then see that it used the code.
    select * into hit from public.join_tokens
        where token_hash = extensions.digest(p_token, 'sha256')
          and household_id = p_household
          and expires_at > now()
        for update;
    if not found then return false; end if;
    -- Already used: yes only to a phone that's in the family now.
    if hit.used_at is not null then return public.is_member(p_household); end if;
    update public.join_tokens set used_at = now() where token_hash = hit.token_hash;
    insert into public.household_devices (household_id, user_id) values (p_household, auth.uid())
        on conflict do nothing;
    return true;
end $$;
