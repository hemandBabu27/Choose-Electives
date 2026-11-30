-- Store only the student's selected course in each elective basket.
-- Existing records keep their current first-ranked course; all lower preferences are discarded.
update public.elective_preferences
set
  pe1_preferences = case
    when jsonb_typeof(pe1_preferences) = 'array' and jsonb_array_length(pe1_preferences) > 0
      then jsonb_build_array(pe1_preferences -> 0)
    else '[]'::jsonb
  end,
  pe2_preferences = case
    when jsonb_typeof(pe2_preferences) = 'array' and jsonb_array_length(pe2_preferences) > 0
      then jsonb_build_array(pe2_preferences -> 0)
    else '[]'::jsonb
  end
where
  (jsonb_typeof(pe1_preferences) = 'array' and jsonb_array_length(pe1_preferences) > 1)
  or
  (jsonb_typeof(pe2_preferences) = 'array' and jsonb_array_length(pe2_preferences) > 1);
