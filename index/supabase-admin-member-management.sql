-- Supabase SQL Editor: Rollen vergeben und registrierte Nutzer entfernen
-- Voraussetzung: public.profiles und public.current_member_role() existieren bereits.

create or replace function public.set_member_role(target_username text, new_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if public.current_member_role() not in ('admin', 'admin2') then
        raise exception 'Nur Admins duerfen Rollen aendern';
    end if;

    if new_role not in ('admin', 'admin2', 'ordentlich', 'foerder', 'neu') then
        raise exception 'Ungueltige Rolle';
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
        raise exception 'Nur Admins duerfen Nutzer entfernen';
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
