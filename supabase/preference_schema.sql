-- Choose-Electives preference collection
create extension if not exists pgcrypto;

create table if not exists public.elective_preferences (
  id uuid primary key default gen_random_uuid(),
  student_name text not null,
  roll_number text not null unique,
  pin_hash text not null,
  pe1_preferences text[] not null,
  pe2_preferences text[] not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint roll_number_format check (roll_number ~ '^[A-Za-z0-9/-]{3,30}$'),
  constraint pe1_count check (cardinality(pe1_preferences) between 1 and 2),
  constraint pe2_count check (cardinality(pe2_preferences) between 1 and 2)
);

create table if not exists public.preference_pin_attempts (
  roll_number text primary key,
  failed_attempts integer not null default 0,
  locked_until timestamptz
);

alter table public.elective_preferences enable row level security;
alter table public.preference_pin_attempts enable row level security;

-- No direct anonymous table access. Students use the PIN-checking RPCs.
revoke all on public.elective_preferences from anon, authenticated;
revoke all on public.preference_pin_attempts from anon, authenticated;
grant execute on function public.submit_elective_preferences(text,text,text,text[],text[]) to anon, authenticated;
grant execute on function public.retrieve_elective_preferences(text,text) to anon, authenticated;
grant execute on function public.update_elective_preferences(text,text,text,text,text[],text[]) to anon, authenticated;

create or replace function public.submit_elective_preferences(
  p_name text, p_roll text, p_pin text, p_pe1 text[], p_pe2 text[]
) returns jsonb language plpgsql security definer set search_path=public,extensions as $$
declare v_roll text := upper(trim(p_roll));
begin
  if length(trim(p_name)) < 2 or v_roll !~ '^[A-Z0-9/-]{3,30}$' then
    raise exception 'Enter a valid name and roll number';
  end if;
  if p_pin !~ '^\d{6,12}$' then raise exception 'PIN must contain 6 to 12 digits'; end if;
  if coalesce(array_length(p_pe1,1),0) not between 1 and 2 or coalesce(array_length(p_pe2,1),0) not between 1 and 2 then
    raise exception 'Choose at least one and at most two preferences in each elective group';
  end if;
  if exists(select 1 from public.elective_preferences where roll_number=v_roll) then
    raise exception 'A submission already exists for this roll number. Use Retrieve / Edit instead.';
  end if;
  insert into public.elective_preferences(student_name,roll_number,pin_hash,pe1_preferences,pe2_preferences)
  values(trim(p_name),v_roll,crypt(p_pin,gen_salt('bf')),p_pe1,p_pe2);
  return jsonb_build_object('ok',true,'message','Preferences submitted successfully');
end $$;

create or replace function public.retrieve_elective_preferences(p_roll text,p_pin text)
returns jsonb language plpgsql security definer set search_path=public,extensions as $$
declare v_roll text := upper(trim(p_roll)); v_row public.elective_preferences%rowtype; v_attempt public.preference_pin_attempts%rowtype;
begin
  select * into v_attempt from public.preference_pin_attempts where roll_number=v_roll;
  if found and v_attempt.locked_until is not null and v_attempt.locked_until > now() then
    raise exception 'Too many incorrect PIN attempts. Try again after 15 minutes.';
  end if;
  select * into v_row from public.elective_preferences where roll_number=v_roll;
  if not found or v_row.pin_hash <> crypt(p_pin,v_row.pin_hash) then
    insert into public.preference_pin_attempts(roll_number,failed_attempts,locked_until)
    values(v_roll,1,null)
    on conflict(roll_number) do update set
      failed_attempts=case when public.preference_pin_attempts.locked_until is not null and public.preference_pin_attempts.locked_until <= now() then 1 else public.preference_pin_attempts.failed_attempts+1 end,
      locked_until=case when public.preference_pin_attempts.failed_attempts+1 >= 5 then now()+interval '15 minutes' else null end;
    raise exception 'Roll number or PIN is incorrect';
  end if;
  delete from public.preference_pin_attempts where roll_number=v_roll;
  return jsonb_build_object('student_name',v_row.student_name,'roll_number',v_row.roll_number,'pe1_preferences',v_row.pe1_preferences,'pe2_preferences',v_row.pe2_preferences,'updated_at',v_row.updated_at);
end $$;

create or replace function public.update_elective_preferences(
  p_roll text,p_pin text,p_name text,p_unused text,p_pe1 text[],p_pe2 text[]
) returns jsonb language plpgsql security definer set search_path=public,extensions as $$
declare v_roll text := upper(trim(p_roll)); v_hash text;
begin
  select pin_hash into v_hash from public.elective_preferences where roll_number=v_roll;
  if v_hash is null or v_hash <> crypt(p_pin,v_hash) then raise exception 'Roll number or PIN is incorrect'; end if;
  if length(trim(p_name)) < 2 or coalesce(array_length(p_pe1,1),0) not between 1 and 2 or coalesce(array_length(p_pe2,1),0) not between 1 and 2 then
    raise exception 'Check your name and preference selections';
  end if;
  update public.elective_preferences set student_name=trim(p_name),pe1_preferences=p_pe1,pe2_preferences=p_pe2,updated_at=now() where roll_number=v_roll;
  return jsonb_build_object('ok',true,'message','Preferences updated successfully');
end $$;

-- Admin access is restricted to the authenticated allowlisted email.
create policy "Admin can view preferences" on public.elective_preferences
for select to authenticated
using ((auth.jwt()->>'email')='admin@gmail.com');
create policy "Admin can update preferences" on public.elective_preferences
for update to authenticated
using ((auth.jwt()->>'email')='admin@gmail.com')
with check ((auth.jwt()->>'email')='admin@gmail.com');
create policy "Admin can delete preferences" on public.elective_preferences
for delete to authenticated
using ((auth.jwt()->>'email')='admin@gmail.com');
grant select,update,delete on public.elective_preferences to authenticated;
