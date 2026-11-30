-- Choose-Electives preference portal
create extension if not exists pgcrypto;

create table if not exists public.elective_preferences (
  id uuid primary key default gen_random_uuid(),
  roll_number text not null unique,
  student_name text not null,
  pe1_preferences jsonb not null,
  pe2_preferences jsonb not null,
  pin_salt text not null,
  pin_hash text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint roll_number_format check (roll_number ~ '^[A-Za-z0-9-]{3,30}$'),
  constraint name_length check (char_length(student_name) between 2 and 100),
  constraint pe1_array check (jsonb_typeof(pe1_preferences) = 'array'),
  constraint pe2_array check (jsonb_typeof(pe2_preferences) = 'array')
);

create table if not exists public.preference_pin_attempts (
  roll_number text primary key,
  attempts integer not null default 0,
  window_started_at timestamptz not null default now(),
  locked_until timestamptz
);

alter table public.elective_preferences enable row level security;
alter table public.preference_pin_attempts enable row level security;

-- All access is performed by the Edge Function using its server-side service-role key.
revoke all on public.elective_preferences from anon, authenticated;
revoke all on public.preference_pin_attempts from anon, authenticated;

create index if not exists elective_preferences_created_at_idx on public.elective_preferences(created_at desc);
