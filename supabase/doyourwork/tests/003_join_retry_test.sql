-- Tests for 003_join_retry.sql. Paste the whole file into the SQL Editor of a Supabase branch or a
-- local database that has 001, 002 and 003, not the live project. It makes its own family, stops at
-- the first check that fails, and rolls everything back. "All join retry checks passed" means it's good.
--
-- The job: when I scan the family's code and the connection drops before the answer comes back,
-- I want to scan the same code again, so I can finish joining without asking for a new one.

begin;

-- Three phones: the admin's, the one joining, and a stranger's that photographed the code.
insert into auth.users (id) values
    ('00000000-0000-4000-8000-00000000000a'),
    ('00000000-0000-4000-8000-00000000000b'),
    ('00000000-0000-4000-8000-00000000000c');

-- Makes the calls that follow come from this phone ('' is signed out), as the API does.
create function pg_temp.as_phone(id text) returns void language sql as $$
    select set_config('request.jwt.claim.sub', id, true),
           set_config('request.jwt.claims', case when id = '' then '' else json_build_object('sub', id, 'role', 'authenticated')::text end, true);
$$;
create function pg_temp.expect(ok boolean, what text) returns void language plpgsql as $$
begin
    if ok is distinct from true then raise exception 'FAILED: %', what; end if;
end $$;

do $$
declare
    fam   constant uuid  := '00000000-0000-4000-8000-0000000000f1';
    admin constant text  := '00000000-0000-4000-8000-00000000000a';
    phone constant text  := '00000000-0000-4000-8000-00000000000b';
    other constant text  := '00000000-0000-4000-8000-00000000000c';
    code1 constant bytea := decode(repeat('11', 32), 'hex');
    code2 constant bytea := decode(repeat('22', 32), 'hex');
    code3 constant bytea := decode(repeat('33', 32), 'hex');
    n int;
    refused boolean;
begin
    -- Given a family and a fresh code
    perform pg_temp.as_phone(admin);
    perform public.create_household(fam);
    perform public.create_join_token(fam, extensions.digest(code1, 'sha256'));

    -- When a new phone scans it, then it joins
    perform pg_temp.as_phone(phone);
    perform pg_temp.expect(public.join_household(fam, code1), 'a fresh code joins');
    perform pg_temp.expect(public.is_member(fam), 'the phone is in the family');

    -- Given the answer was lost, when the same phone scans the same code, then it's told yes, and it's listed once
    perform pg_temp.expect(public.join_household(fam, code1), 'the same phone can use its code again');
    select count(*) into n from public.household_devices where household_id = fam and user_id = phone::uuid;
    perform pg_temp.expect(n = 1, 'the phone is listed once');

    -- Given a used code, when a stranger scans it, then they're refused and not added
    perform pg_temp.as_phone(other);
    perform pg_temp.expect(not public.join_household(fam, code1), 'a used code refuses another phone');
    perform pg_temp.expect(not public.is_member(fam), 'the other phone was not added');

    -- Given a code for one family, when it's tried on another, or the code is wrong, then it's refused
    perform pg_temp.as_phone(phone);
    perform pg_temp.expect(not public.join_household('00000000-0000-4000-8000-0000000000f2', code1), 'a code only works for its own family');
    perform pg_temp.expect(not public.join_household(fam, code3), 'a wrong code is refused, even for a member');

    -- Given the admin removed the phone, when it scans its used code, then it can't come back
    perform pg_temp.as_phone(admin);
    perform public.remove_device(fam, phone::uuid);
    perform pg_temp.as_phone(phone);
    perform pg_temp.expect(not public.join_household(fam, code1), 'a removed phone is refused');
    perform pg_temp.expect(not public.is_member(fam), 'a removed phone stays out');

    -- Given the admin makes a new code, when the phone scans it, then it joins, and the old used code is gone
    perform pg_temp.as_phone(admin);
    perform public.create_join_token(fam, extensions.digest(code2, 'sha256'));
    perform pg_temp.as_phone(phone);
    perform pg_temp.expect(public.join_household(fam, code2), 'a new code joins');
    perform pg_temp.expect(not public.join_household(fam, code1), 'a new code clears the used one');

    -- Given a used code that has expired, when its phone scans it, then it's refused
    update public.join_tokens set expires_at = now() - interval '1 second' where token_hash = extensions.digest(code2, 'sha256');
    perform pg_temp.expect(not public.join_household(fam, code2), 'an expired used code is refused');

    -- Given an unused code that has expired, when a new phone scans it, then it's refused and not added
    perform pg_temp.as_phone(admin);
    perform public.create_join_token(fam, extensions.digest(code3, 'sha256'));
    update public.join_tokens set expires_at = now() - interval '1 second' where token_hash = extensions.digest(code3, 'sha256');
    perform pg_temp.as_phone(other);
    perform pg_temp.expect(not public.join_household(fam, code3), 'an expired code is refused');
    perform pg_temp.expect(not public.is_member(fam), 'an expired code adds nobody');

    -- Given nobody is signed in, when a code is tried, then it's an error
    perform pg_temp.as_phone('');
    refused := false;
    begin
        perform public.join_household(fam, code1);
    exception when sqlstate '28000' then refused := true;
    end;
    perform pg_temp.expect(refused, 'signed-out callers are refused');

    -- Who may call it hasn't changed, and it still answers true or false
    perform pg_temp.expect(has_function_privilege('authenticated', 'public.join_household(uuid, bytea)', 'execute'), 'signed-in phones may call it');
    perform pg_temp.expect(not has_function_privilege('anon', 'public.join_household(uuid, bytea)', 'execute'), 'signed-out callers may not');
    perform pg_temp.expect((select prorettype = 'boolean'::regtype and prosecdef from pg_proc where oid = 'public.join_household(uuid, bytea)'::regprocedure),
                           'the answer is still true or false');
end $$;

select 'All join retry checks passed' as result;

rollback;
