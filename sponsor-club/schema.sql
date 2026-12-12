create table if not exists public.sponsor_profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 company_name text, contact_name text, phone text,
 role text not null default 'sponsor' check (role in ('sponsor','admin')),
 created_at timestamptz not null default now()
);
create table if not exists public.sponsor_applications (
 id uuid primary key default gen_random_uuid(),
 user_id uuid references auth.users(id) on delete set null,
 company_name text not null, contact_name text not null, email text not null, phone text not null,
 plan text not null check (plan in ('Bronze','Silver','Gold','Platinum')),
 project text, amount numeric(14,2), message text,
 status text not null default 'pending' check (status in ('pending','under_review','approved','rejected','completed')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create or replace function public.is_sponsor_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.sponsor_profiles where id=auth.uid() and role='admin'); $$;
alter table public.sponsor_profiles enable row level security;
alter table public.sponsor_applications enable row level security;
drop policy if exists "profile read own or admin" on public.sponsor_profiles;
create policy "profile read own or admin" on public.sponsor_profiles for select to authenticated using (id=auth.uid() or public.is_sponsor_admin());
drop policy if exists "profile update own basic" on public.sponsor_profiles;
create policy "profile update own basic" on public.sponsor_profiles for update to authenticated using (id=auth.uid()) with check (id=auth.uid() and role='sponsor');
drop policy if exists "applications submit public" on public.sponsor_applications;
create policy "applications submit public" on public.sponsor_applications for insert to anon,authenticated with check (user_id is null or user_id=auth.uid());
drop policy if exists "applications read own or admin" on public.sponsor_applications;
create policy "applications read own or admin" on public.sponsor_applications for select to authenticated using ((user_id is not null and user_id=auth.uid()) or public.is_sponsor_admin());
drop policy if exists "applications admin update" on public.sponsor_applications;
create policy "applications admin update" on public.sponsor_applications for update to authenticated using (public.is_sponsor_admin()) with check (public.is_sponsor_admin());
-- Create a sponsor profile automatically when a new auth user registers.
create or replace function public.handle_new_sponsor_user()
returns trigger language plpgsql security definer set search_path=public
as $ begin
 insert into public.sponsor_profiles(id,company_name,contact_name,phone)
 values(new.id, new.raw_user_meta_data->>'company_name', new.raw_user_meta_data->>'contact_name', new.raw_user_meta_data->>'phone')
 on conflict (id) do nothing;
 return new;
end; $;
drop trigger if exists on_auth_user_created_sponsor on auth.users;
create trigger on_auth_user_created_sponsor after insert on auth.users
for each row execute procedure public.handle_new_sponsor_user();
-- After creating the administrator account, promote its auth user UUID:
-- update public.sponsor_profiles set role='admin' where id='AUTH_USER_UUID';
