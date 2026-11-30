-- Migrate any previously submitted 2023-prefixed preference codes to the
-- corresponding 2024-scheme codes. Safe to run more than once.
update public.elective_preferences
set
  pe1_preferences = coalesce((
    select jsonb_agg(to_jsonb(case value
      when '23ERE644' then '24ERE644'
      when '23ERE664' then '24ERE664'
      else value
    end) order by ord)
    from jsonb_array_elements_text(pe1_preferences) with ordinality as p(value, ord)
  ), '[]'::jsonb),
  pe2_preferences = coalesce((
    select jsonb_agg(to_jsonb(case value
      when '23ERE625' then '24ERE625'
      when '23ERE655' then '24ERE655'
      else value
    end) order by ord)
    from jsonb_array_elements_text(pe2_preferences) with ordinality as p(value, ord)
  ), '[]'::jsonb)
where pe1_preferences::text like '%23ERE%'
   or pe2_preferences::text like '%23ERE%';
