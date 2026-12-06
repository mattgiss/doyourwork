-- DOYOURWORK relay: push notifications for approvals (docs/design/approval-push.md).
--
-- Run once in the DOYOURWORK project's SQL Editor, after 001_relay.sql.
--
-- The server still can't read anything. A phone that sends a chore for approval (or approves one)
-- seals the notification's words with the family key and hands the sealed blob to the `push`
-- Edge Function, which passes it to Apple or Google unopened. The phones that get it open it with
-- the same key. What the server holds here: each device's push token, which platform it's on, and
-- a few tags that are HMACs under the family key (so "the approvers" or "Riley's phone" don't show).

create table public.push_tokens (
    household_id uuid        not null,
    user_id      uuid        not null,
    platform     text        not null check (platform in ('apns', 'fcm')),
    token        text        not null check (length(token) between 8 and 4096),
    -- Debug iPhone builds get their tokens from Apple's sandbox; TestFlight and the App Store don't.
    sandbox      boolean     not null default false,
    -- Who this phone is for, as HMACs the phones make with the family key.
    tags         text[]      not null default '{}' check (cardinality(tags) <= 16),
    updated_at   timestamptz not null default now(),
    primary key (household_id, user_id),
    -- A phone removed from the family (or a family deleted) loses its token with it.
    foreign key (household_id, user_id) references public.household_devices (household_id, user_id) on delete cascade
);

-- One row per push sent, kept for an hour, so one household can't send without limit.
create table public.push_sends (
    household_id uuid        not null references public.households (id) on delete cascade,
    sent_at      timestamptz not null default now()
);
create index push_sends_idx on public.push_sends (household_id, sent_at);

alter table public.push_tokens enable row level security;
alter table public.push_sends  enable row level security;
revoke all on public.push_tokens, public.push_sends from anon, authenticated;
-- No policies: only the functions below touch these tables.

-- This phone's token and tags, or no token to stop getting pushes here.
create function public.set_push_token(p_household uuid, p_platform text, p_token text default null,
                                      p_sandbox boolean default false, p_tags text[] default '{}')
returns void
language plpgsql security definer set search_path = '' as $$
begin
    if not public.is_member(p_household) then raise exception 'not a member' using errcode = '42501'; end if;
    if p_token is null then
        delete from public.push_tokens where household_id = p_household and user_id = auth.uid();
        return;
    end if;
    -- A token belongs to one phone: if it moved to another sign-in (the app was reinstalled), drop the old row.
    delete from public.push_tokens where token = p_token and not (household_id = p_household and user_id = auth.uid());
    insert into public.push_tokens (household_id, user_id, platform, token, sandbox, tags, updated_at)
        values (p_household, auth.uid(), p_platform, p_token, coalesce(p_sandbox, false), coalesce(p_tags, '{}'), now())
    on conflict (household_id, user_id) do update
        set platform = excluded.platform, token = excluded.token, sandbox = excluded.sandbox,
            tags = excluded.tags, updated_at = now();
end $$;

-- For the `push` Edge Function, called with the sending phone's own sign-in: the other phones in its
-- household with any of these tags. Counts toward a limit of 120 a household an hour.
create function public.push_targets(p_household uuid, p_tags text[])
returns table (platform text, token text, sandbox boolean)
language plpgsql security definer set search_path = '' as $$
begin
    if not public.is_member(p_household) then raise exception 'not a member' using errcode = '42501'; end if;
    delete from public.push_sends where sent_at < now() - interval '1 hour';
    if (select count(*) from public.push_sends s where s.household_id = p_household) >= 120 then
        raise exception 'too many pushes' using errcode = '54000';
    end if;
    insert into public.push_sends (household_id) values (p_household);
    return query
        select t.platform, t.token, t.sandbox from public.push_tokens t
        where t.household_id = p_household and t.user_id <> auth.uid() and t.tags && p_tags;
end $$;

-- For the `push` Edge Function: Apple or Google said this token is no good any more.
create function public.drop_push_token(p_household uuid, p_token text) returns void
language plpgsql security definer set search_path = '' as $$
begin
    if not public.is_member(p_household) then raise exception 'not a member' using errcode = '42501'; end if;
    delete from public.push_tokens where household_id = p_household and token = p_token;
end $$;

revoke execute on function
    public.set_push_token(uuid, text, text, boolean, text[]),
    public.push_targets(uuid, text[]),
    public.drop_push_token(uuid, text)
from public, anon;

grant execute on function
    public.set_push_token(uuid, text, text, boolean, text[]),
    public.push_targets(uuid, text[]),
    public.drop_push_token(uuid, text)
to authenticated;
