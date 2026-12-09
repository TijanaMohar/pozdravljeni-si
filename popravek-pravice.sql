-- Zaženi enkrat v Supabase > SQL Editor (po supabase.sql).
grant usage on schema public to authenticated;
grant select, insert on public.profiles to authenticated;
grant update (name, color, bio, school, study, days, hours, skills,
              industry, city, size, seeks, pay) on public.profiles to authenticated;
grant select, insert, update, delete on public.likes to authenticated;
grant select, insert, update on public.threads to authenticated;
grant select, insert on public.messages to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on function public.my_role(), public.is_participant(uuid) to authenticated;
