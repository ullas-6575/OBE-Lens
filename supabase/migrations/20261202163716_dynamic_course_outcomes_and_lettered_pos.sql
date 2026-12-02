begin;

-- Keep any number of COs; a statement may be empty or omitted.
create or replace function private.validate_course() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare c jsonb; p jsonb; codes text[] := '{}';
begin
  for c in select value from jsonb_array_elements(new.outcomes) loop
    if jsonb_typeof(c->'code') is distinct from 'string'
      or coalesce(c->>'code', '') !~ '^CO[1-9][0-9]*$'
      or c->>'code' = any(codes)
      or jsonb_typeof(c->'pos') is distinct from 'array'
      or (c ? 'description' and jsonb_typeof(c->'description') is distinct from 'string') then
      raise exception 'Outcomes need unique CO codes, optional text statements and PO links';
    end if;
    codes := array_append(codes, c->>'code');
    for p in select value from jsonb_array_elements(c->'pos') loop
      if jsonb_typeof(p) is distinct from 'string'
        or (p #>> '{}') !~ '^PO\([a-l]\)$' then
        raise exception 'Invalid PO code. Use PO(a) through PO(l)';
      end if;
    end loop;
  end loop;
  if tg_op = 'UPDATE' then
    if new.id <> old.id then raise exception 'Course identity cannot change'; end if;
    if exists(select 1 from public.exams e join public.offerings o on o.id=e.offering_id,
      lateral jsonb_array_elements(e.questions) q
      where o.course_id=new.id and not (q->>'co' = any(codes))) then
      raise exception 'An exam uses a removed CO. Update its mappings first';
    end if;
    new.revision := old.revision + 1;
  end if;
  return new;
end $$;

-- Preserve CO definitions and PO relationships while replacing numeric PO codes.
with normalized as (
  select c.id, jsonb_agg(
    jsonb_set(co.value, '{pos}', (
      select coalesce(jsonb_agg(to_jsonb(
        case when (po.value #>> '{}') ~ '^PO([1-9]|1[0-2])$'
          then 'PO(' || chr(96 + substring(po.value #>> '{}' from 3)::int) || ')'
          else po.value #>> '{}'
        end) order by po.ordinality), '[]'::jsonb)
      from jsonb_array_elements(co.value->'pos') with ordinality as po
    )) order by co.ordinality) as outcomes
  from public.courses c
  cross join lateral jsonb_array_elements(c.outcomes) with ordinality as co
  group by c.id
)
update public.courses c set outcomes = normalized.outcomes
from normalized
where c.id = normalized.id and c.outcomes is distinct from normalized.outcomes;

commit;
