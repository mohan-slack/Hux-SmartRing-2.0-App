-- Circles: 2–6 people who keep each other going (a couple, siblings, a
-- parent, gym friends). Pairing by a 6-digit code, valid 10 minutes.
-- No public feed, no strangers, no health data: only activity events
-- ("finished an after-dinner walk"), goals and reactions. Health records,
-- medicines, Face check and cycle are never sent here.
--
-- Everything cascades from auth.users, so delete-account removes it.
-- Leaving a Circle deletes your events from it.

create table if not exists public.circles (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.circle_members (
  circle_id uuid not null references public.circles (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 30),
  share_activity boolean not null default true,
  share_goals boolean not null default true,
  joined_at timestamptz not null default now(),
  primary key (circle_id, user_id)
);

create table if not exists public.circle_invites (
  code text primary key check (code ~ '^[0-9]{6}$'),
  circle_id uuid not null references public.circles (id) on delete cascade,
  created_by uuid not null references auth.users (id) on delete cascade,
  expires_at timestamptz not null
);

create table if not exists public.circle_events (
  id bigint generated always as identity primary key,
  circle_id uuid not null references public.circles (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('activity', 'goal', 'reaction')),
  -- Short plain text the app writes ("Full body A", "Walk 4× this week: 3/4").
  label text not null check (char_length(label) between 1 and 80),
  -- For reactions: the event reacted to.
  reply_to bigint references public.circle_events (id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists circle_events_circle_idx on public.circle_events (circle_id, created_at desc);
create index if not exists circle_members_user_idx on public.circle_members (user_id);

alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.circle_invites enable row level security;
alter table public.circle_events enable row level security;

-- Membership check without RLS recursion.
create or replace function public.is_circle_member(c uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.circle_members m where m.circle_id = c and m.user_id = auth.uid());
$$;

revoke all on public.circles, public.circle_members, public.circle_invites, public.circle_events from anon;
revoke all on public.circle_invites from authenticated;  -- only through the functions below
grant select on public.circles, public.circle_members, public.circle_events to authenticated;
grant insert, delete on public.circle_events to authenticated;
grant update (share_activity, share_goals, display_name) on public.circle_members to authenticated;

drop policy if exists circles_read on public.circles;
create policy circles_read on public.circles for select to authenticated using (public.is_circle_member(id));

drop policy if exists members_read on public.circle_members;
create policy members_read on public.circle_members for select to authenticated using (public.is_circle_member(circle_id));

drop policy if exists members_update_self on public.circle_members;
create policy members_update_self on public.circle_members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists events_read on public.circle_events;
create policy events_read on public.circle_events for select to authenticated using (public.is_circle_member(circle_id));

-- Post only as yourself, only to your Circles, only what you chose to share.
drop policy if exists events_insert on public.circle_events;
create policy events_insert on public.circle_events for insert to authenticated with check (
  user_id = auth.uid()
  and exists (
    select 1 from public.circle_members m
    where m.circle_id = circle_events.circle_id and m.user_id = auth.uid()
      and (
        (circle_events.kind = 'activity' and m.share_activity)
        or (circle_events.kind = 'goal' and m.share_goals)
        or circle_events.kind = 'reaction'
      )
  )
);

drop policy if exists events_delete_own on public.circle_events;
create policy events_delete_own on public.circle_events for delete to authenticated using (user_id = auth.uid());

-- A fresh 6-digit code for a Circle (members only; 10 minutes).
create or replace function public.circle_new_code(c uuid)
returns text language plpgsql volatile security definer set search_path = public as $$
declare
  code text;
begin
  if not public.is_circle_member(c) then raise exception 'not a member'; end if;
  if (select count(*) from public.circle_members where circle_id = c) >= 6 then raise exception 'circle full'; end if;
  delete from public.circle_invites where expires_at < now();
  loop
    code := lpad((floor(random() * 1000000))::int::text, 6, '0');
    begin
      insert into public.circle_invites (code, circle_id, created_by, expires_at)
      values (code, c, auth.uid(), now() + interval '10 minutes');
      return code;
    exception when unique_violation then
      -- try another code
    end;
  end loop;
end;
$$;

-- Start a Circle: you become its first member and get a code to share.
create or replace function public.circle_create(circle_name text, my_name text)
returns json language plpgsql volatile security definer set search_path = public as $$
declare
  c uuid;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  insert into public.circles (name, created_by) values (trim(circle_name), auth.uid()) returning id into c;
  insert into public.circle_members (circle_id, user_id, display_name) values (c, auth.uid(), trim(my_name));
  return json_build_object('circle_id', c, 'code', public.circle_new_code(c));
end;
$$;

-- Code guessing: at most 10 tries per person per hour (1,000,000 codes,
-- each valid 10 minutes).
create table if not exists public.circle_code_tries (
  user_id uuid not null references auth.users (id) on delete cascade,
  at timestamptz not null default now()
);
create index if not exists circle_code_tries_idx on public.circle_code_tries (user_id, at);
alter table public.circle_code_tries enable row level security;
revoke all on public.circle_code_tries from anon, authenticated;

create or replace function public.circle_try()
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  delete from public.circle_code_tries where at < now() - interval '1 hour';
  if (select count(*) from public.circle_code_tries where user_id = auth.uid()) >= 10 then
    raise exception 'too many tries';
  end if;
  insert into public.circle_code_tries (user_id) values (auth.uid());
end;
$$;

-- What a code would join, so the app can ask "Join Gupta family?" first.
create or replace function public.circle_peek(join_code text)
returns json language plpgsql volatile security definer set search_path = public as $$
declare
  out json;
begin
  perform public.circle_try();
  select json_build_object('circle_id', c.id, 'name', c.name,
    'members', (select json_agg(m.display_name order by m.joined_at) from public.circle_members m where m.circle_id = c.id))
  into out
  from public.circle_invites i join public.circles c on c.id = i.circle_id
  where i.code = join_code and i.expires_at > now();
  return out;
end;
$$;

-- Join with a code. One use per code. Null = wrong or expired code.
create or replace function public.circle_join(join_code text, my_name text)
returns uuid language plpgsql volatile security definer set search_path = public as $$
declare
  c uuid;
begin
  perform public.circle_try();
  select circle_id into c from public.circle_invites where code = join_code and expires_at > now();
  -- Wrong or expired: return null (not an error) so the try still counts.
  if c is null then return null; end if;
  if (select count(*) from public.circle_members where circle_id = c) >= 6 then raise exception 'circle full'; end if;
  insert into public.circle_members (circle_id, user_id, display_name)
  values (c, auth.uid(), trim(my_name)) on conflict do nothing;
  delete from public.circle_invites where code = join_code;
  return c;
end;
$$;

-- Leave: your events go with you; the last one out deletes the Circle.
create or replace function public.circle_leave(c uuid)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  delete from public.circle_events where circle_id = c and user_id = auth.uid();
  delete from public.circle_members where circle_id = c and user_id = auth.uid();
  if not exists (select 1 from public.circle_members where circle_id = c) then
    delete from public.circles where id = c;
  end if;
end;
$$;

revoke all on function public.circle_try() from public, anon, authenticated;
revoke all on function public.circle_new_code(uuid), public.circle_create(text, text), public.circle_peek(text),
  public.circle_join(text, text), public.circle_leave(uuid), public.is_circle_member(uuid) from public, anon;
grant execute on function public.circle_new_code(uuid), public.circle_create(text, text), public.circle_peek(text),
  public.circle_join(text, text), public.circle_leave(uuid), public.is_circle_member(uuid) to authenticated;

-- Retention: events older than 90 days. Run daily (pg_cron):
--   select cron.schedule('purge-circle-events', '25 3 * * *',
--     $$delete from public.circle_events where created_at < now() - interval '90 days'$$);
