-- Remove student PIN authentication completely.
-- Student lookup is roll-number-only and read-only; student edits are admin-only.
alter table public.elective_preferences
  drop column if exists pin_hash,
  drop column if exists pin_salt;

drop table if exists public.preference_pin_attempts;
