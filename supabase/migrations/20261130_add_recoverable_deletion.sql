-- Enable recoverable deletion for preference submissions.
-- Existing submissions remain active because deleted_at defaults to NULL.
alter table public.elective_preferences
  add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by text;

create index if not exists elective_preferences_deleted_at_idx
  on public.elective_preferences(deleted_at desc)
  where deleted_at is not null;
