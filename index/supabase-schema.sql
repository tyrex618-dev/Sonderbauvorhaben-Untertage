-- Vereinswebsite: initial Supabase schema
-- Run this file once in Supabase Dashboard -> SQL Editor -> New query.

create table if not exists public.profiles (
    id uuid primary key references auth.users(id) on delete cascade,
    username text unique not null,
    display_name text not null default '',
    role text not null default 'neu' check (role in ('admin', 'admin2', 'ordentlich', 'foerder', 'neu')),
    presence_status text not null default 'online' check (presence_status in ('online', 'away', 'dnd', 'invisible')),
    last_seen_at timestamptz,
    chat_muted boolean not null default false,
    member_banned boolean not null default false,
    created_at timestamptz not null default now()
);

create table if not exists public.chat_messages (
    id uuid primary key default gen_random_uuid(),
    author_id uuid not null references public.profiles(id) on delete cascade,
    message text not null check (char_length(message) between 1 and 5000),
    created_at timestamptz not null default now()
);

create table if not exists public.news_posts (
    id uuid primary key default gen_random_uuid(),
    author_id uuid not null references public.profiles(id) on delete cascade,
    title text not null default '',
    content text not null default '',
    image_url text,
    video_url text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create table if not exists public.registration_rate_limits (
    rate_key text primary key,
    window_started_at timestamptz not null default now(),
    attempt_count integer not null default 0,
    updated_at timestamptz not null default now()
);

alter table public.registration_rate_limits enable row level security;

create or replace function public.consume_registration_attempt(rate_key_input text, window_minutes integer, max_attempts integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
    current_row public.registration_rate_limits;
begin
    select * into current_row
    from public.registration_rate_limits
    where rate_key = rate_key_input
    for update;

    if current_row is null or current_row.window_started_at < now() - make_interval(mins => window_minutes) then
        insert into public.registration_rate_limits (rate_key, window_started_at, attempt_count, updated_at)
        values (rate_key_input, now(), 1, now())
        on conflict (rate_key) do update
        set window_started_at = now(), attempt_count = 1, updated_at = now();
        return true;
    end if;

    if current_row.attempt_count >= max_attempts then
        update public.registration_rate_limits set updated_at = now() where rate_key = rate_key_input;
        return false;
    end if;

    update public.registration_rate_limits
    set attempt_count = attempt_count + 1, updated_at = now()
    where rate_key = rate_key_input;
    return true;
end;
$$;

revoke all on function public.consume_registration_attempt(text, integer, integer) from public;
grant execute on function public.consume_registration_attempt(text, integer, integer) to service_role;

create or replace function public.current_member_role()
returns text
language sql
security definer
set search_path = public
stable
as $$
    select role from public.profiles where id = auth.uid();
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    insert into public.profiles (id, username, display_name)
    values (
        new.id,
        coalesce(new.raw_user_meta_data ->> 'username', new.email),
        coalesce(new.raw_user_meta_data ->> 'display_name', '')
    );
    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.chat_messages enable row level security;
alter table public.news_posts enable row level security;

drop policy if exists "Members can view profiles" on public.profiles;
create policy "Members can view profiles"
on public.profiles for select
to authenticated
using (true);

drop policy if exists "Members can update own presence" on public.profiles;

create or replace function public.update_own_presence(new_status text, new_last_seen_at timestamptz)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if new_status not in ('online', 'away', 'dnd', 'invisible') then
        raise exception 'Ungültiger Status';
    end if;

    update public.profiles
    set presence_status = new_status,
        last_seen_at = new_last_seen_at
    where id = auth.uid();
end;
$$;

revoke all on function public.update_own_presence(text, timestamptz) from public;
grant execute on function public.update_own_presence(text, timestamptz) to authenticated;

create or replace function public.set_member_moderation(target_username text, mute_chat boolean, ban_member boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if public.current_member_role() not in ('admin', 'admin2') then
        raise exception 'Nur Admins dürfen Moderationen ändern';
    end if;

    update public.profiles
    set chat_muted = mute_chat,
        member_banned = ban_member
    where username = target_username
      and role not in ('admin', 'admin2');
end;
$$;

revoke all on function public.set_member_moderation(text, boolean, boolean) from public;
grant execute on function public.set_member_moderation(text, boolean, boolean) to authenticated;

create or replace function public.set_member_role(target_username text, new_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if public.current_member_role() not in ('admin', 'admin2') then
        raise exception 'Nur Admins dürfen Rollen ändern';
    end if;

    if new_role not in ('admin', 'admin2', 'ordentlich', 'foerder', 'neu') then
        raise exception 'Ungültige Rolle';
    end if;

    update public.profiles
    set role = new_role
    where username = target_username
      and role not in ('admin', 'admin2');
end;
$$;

revoke all on function public.set_member_role(text, text) from public;
grant execute on function public.set_member_role(text, text) to authenticated;

create or replace function public.delete_member(target_username text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if public.current_member_role() not in ('admin', 'admin2') then
        raise exception 'Nur Admins dürfen Nutzer entfernen';
    end if;

    delete from public.profiles
        where username = target_username
            and role not in ('admin', 'admin2');
end;
$$;

revoke all on function public.delete_member(text) from public;
grant execute on function public.delete_member(text) to authenticated;

create or replace function public.update_own_display_name(new_display_name text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if public.current_member_role() not in ('admin', 'admin2') then
        raise exception 'Nur Admins duerfen den Vorstandsname aendern';
    end if;

    if new_display_name is null or char_length(trim(new_display_name)) < 2 then
        raise exception 'Der Name muss mindestens 2 Zeichen enthalten';
    end if;

    update public.profiles
    set display_name = trim(new_display_name)
    where id = auth.uid();
end;
$$;

revoke all on function public.update_own_display_name(text) from public;
grant execute on function public.update_own_display_name(text) to authenticated;

drop policy if exists "Chat members can read messages" on public.chat_messages;
create policy "Chat members can read messages"
on public.chat_messages for select
to authenticated
using (public.current_member_role() in ('admin', 'admin2', 'ordentlich'));

drop policy if exists "Unmuted chat members can write" on public.chat_messages;
create policy "Unmuted chat members can write"
on public.chat_messages for insert
to authenticated
with check (
    author_id = auth.uid()
    and public.current_member_role() in ('admin', 'admin2', 'ordentlich')
    and not exists (
        select 1 from public.profiles
        where id = auth.uid() and (chat_muted or member_banned)
    )
);

drop policy if exists "Admins can delete chat messages" on public.chat_messages;
create policy "Admins can delete chat messages"
on public.chat_messages for delete
to authenticated
using (public.current_member_role() in ('admin', 'admin2'));

create or replace function public.delete_chat_message(message_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if public.current_member_role() not in ('admin', 'admin2') then
        raise exception 'Nur Admins dürfen Chatnachrichten löschen';
    end if;

    delete from public.chat_messages
    where id = message_id;
end;
$$;

revoke all on function public.delete_chat_message(uuid) from public;
grant execute on function public.delete_chat_message(uuid) to authenticated;

drop policy if exists "Members can read news" on public.news_posts;
drop policy if exists "Everyone can read news" on public.news_posts;
create policy "Everyone can read news"
on public.news_posts for select
to anon, authenticated
using (true);

drop policy if exists "Admins can manage news" on public.news_posts;
create policy "Admins can manage news"
on public.news_posts for all
to authenticated
using (public.current_member_role() in ('admin', 'admin2'))
with check (public.current_member_role() in ('admin', 'admin2'));

create index if not exists chat_messages_created_at_idx on public.chat_messages (created_at desc);
create index if not exists profiles_last_seen_at_idx on public.profiles (last_seen_at desc);
