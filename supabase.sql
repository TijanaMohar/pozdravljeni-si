-- =====================================================================
-- Pozdravljeni.si – shema baze za Supabase
-- Celotno datoteko prilepi v Supabase > SQL Editor > New query in klikni Run.
-- =====================================================================

-- ---------- PROFILI (študenti in podjetja) ----------
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  role        text not null check (role in ('s','c')),      -- s = študent, c = podjetje
  name        text not null default '',
  color       text not null default '#2f45e0',
  bio         text not null default '',
  -- študent
  school      text not null default '',
  study       text not null default '',
  days        text[] not null default '{}',
  hours       text not null default '',
  skills      text[] not null default '{}',
  -- podjetje
  industry    text not null default '',
  city        text not null default '',
  size        text not null default '',
  seeks       text not null default '',
  pay         text not null default '',
  created_at  timestamptz not null default now()
);

-- vloga prijavljenega uporabnika (pomožna funkcija za pravila dostopa)
create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid()
$$;

-- ob registraciji samodejno ustvari profil iz podatkov, vnesenih v obrazec
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, role, name, color)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'role', 's'),
    coalesce(new.raw_user_meta_data->>'name', ''),
    coalesce(new.raw_user_meta_data->>'color', '#2f45e0')
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- VŠEČKI ----------
create table if not exists public.likes (
  student_id  uuid not null references public.profiles(id) on delete cascade,
  company_id  uuid not null references public.profiles(id) on delete cascade,
  seen        boolean not null default false,
  created_at  timestamptz not null default now(),
  primary key (student_id, company_id)
);

-- ---------- POGOVORI ----------
create table if not exists public.threads (
  id               uuid primary key default gen_random_uuid(),
  student_id       uuid not null references public.profiles(id) on delete cascade,
  company_id       uuid not null references public.profiles(id) on delete cascade,
  stage            int  not null default 0 check (stage between 0 and 2),  -- 0 pogovor, 1 intervju, 2 zaposlen
  student_read_at  timestamptz not null default '1970-01-01',
  company_read_at  timestamptz not null default '1970-01-01',
  created_at       timestamptz not null default now(),
  unique (student_id, company_id)
);

create or replace function public.is_participant(t uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.threads
                 where id = t and auth.uid() in (student_id, company_id))
$$;

-- stopnjo (intervju, zaposlitev) lahko spremeni samo podjetje
create or replace function public.guard_stage() returns trigger
language plpgsql as $$
begin
  if new.stage <> old.stage and auth.uid() <> old.company_id then
    raise exception 'Stopnjo lahko spremeni samo podjetje.';
  end if;
  if new.student_id <> old.student_id or new.company_id <> old.company_id then
    raise exception 'Udeležencev pogovora ni mogoče spremeniti.';
  end if;
  return new;
end $$;

drop trigger if exists threads_guard on public.threads;
create trigger threads_guard before update on public.threads
  for each row execute function public.guard_stage();

-- ---------- SPOROČILA ----------
create table if not exists public.messages (
  id          bigint generated always as identity primary key,
  thread_id   uuid not null references public.threads(id) on delete cascade,
  sender_id   uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind        text not null default 'msg' check (kind in ('msg','sys')),
  body        text not null check (char_length(body) between 1 and 2000),
  created_at  timestamptz not null default now()
);
create index if not exists messages_thread_idx on public.messages (thread_id, created_at);

-- =====================================================================
-- PRAVILA DOSTOPA (Row Level Security)
-- =====================================================================
alter table public.profiles enable row level security;
alter table public.likes    enable row level security;
alter table public.threads  enable row level security;
alter table public.messages enable row level security;

-- profili: prijavljeni vidijo vse profile, urejajo samo svojega
drop policy if exists "profili berejo prijavljeni" on public.profiles;
create policy "profili berejo prijavljeni" on public.profiles
  for select to authenticated using (true);
drop policy if exists "svoj profil ustvari" on public.profiles;
create policy "svoj profil ustvari" on public.profiles
  for insert to authenticated with check (id = auth.uid());
drop policy if exists "svoj profil uredi" on public.profiles;
create policy "svoj profil uredi" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- vloge (študent/podjetje) po registraciji ni mogoče spremeniti
revoke update on public.profiles from authenticated, anon;
grant update (name, color, bio, school, study, days, hours, skills,
              industry, city, size, seeks, pay) on public.profiles to authenticated;

-- všečki: vidita jih študent in podjetje; všečka samo študent
drop policy if exists "všečki berejo udeleženci" on public.likes;
create policy "všečki berejo udeleženci" on public.likes
  for select to authenticated using (auth.uid() in (student_id, company_id));
drop policy if exists "študent všečka" on public.likes;
create policy "študent všečka" on public.likes
  for insert to authenticated
  with check (student_id = auth.uid() and public.my_role() = 's');
drop policy if exists "študent odstrani všeček" on public.likes;
create policy "študent odstrani všeček" on public.likes
  for delete to authenticated using (student_id = auth.uid());
drop policy if exists "podjetje označi prebrano" on public.likes;
create policy "podjetje označi prebrano" on public.likes
  for update to authenticated using (company_id = auth.uid());

-- pogovori: vidita jih samo udeleženca; začne ga podjetje
drop policy if exists "pogovore berejo udeleženci" on public.threads;
create policy "pogovore berejo udeleženci" on public.threads
  for select to authenticated using (auth.uid() in (student_id, company_id));
drop policy if exists "podjetje začne pogovor" on public.threads;
create policy "podjetje začne pogovor" on public.threads
  for insert to authenticated
  with check (company_id = auth.uid() and public.my_role() = 'c');
drop policy if exists "udeleženca posodobita pogovor" on public.threads;
create policy "udeleženca posodobita pogovor" on public.threads
  for update to authenticated using (auth.uid() in (student_id, company_id));

-- sporočila: berejo in pišejo samo udeleženci pogovora
drop policy if exists "sporočila berejo udeleženci" on public.messages;
create policy "sporočila berejo udeleženci" on public.messages
  for select to authenticated using (public.is_participant(thread_id));
drop policy if exists "udeleženci pišejo" on public.messages;
create policy "udeleženci pišejo" on public.messages
  for insert to authenticated
  with check (sender_id = auth.uid() and public.is_participant(thread_id)
              and (kind = 'msg' or public.my_role() = 'c'));

-- =====================================================================
-- SPROTNE POSODOBITVE (sporočila se pokažejo brez osveževanja strani)
-- =====================================================================
do $$
begin
  begin alter publication supabase_realtime add table public.messages; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.threads;  exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.likes;    exception when duplicate_object then null; end;
end $$;

-- =====================================================================
-- PRAVICE ZA PRIJAVLJENE UPORABNIKE
-- (novejši projekti Supabase tabelam pravic ne podelijo samodejno)
-- =====================================================================
grant usage on schema public to authenticated;
grant select, insert on public.profiles to authenticated;
grant select, insert, update, delete on public.likes to authenticated;
grant select, insert, update on public.threads to authenticated;
grant select, insert on public.messages to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on function public.my_role(), public.is_participant(uuid) to authenticated;
