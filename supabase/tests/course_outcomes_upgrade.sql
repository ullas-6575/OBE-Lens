do $$
begin
  if not exists(select 1 from public.courses
    where code='LEGACY-PO' and revision=2 and outcomes=
      '[{"code":"CO1","description":"Keep this statement","pos":["PO(a)","PO(b)","PO(c)","PO(d)","PO(e)","PO(f)","PO(g)","PO(h)","PO(i)","PO(j)","PO(k)","PO(l)"]},
        {"code":"CO2","description":"Keep this too","pos":[]}]'::jsonb) then
    raise exception 'PO migration must preserve every CO, statement and PO relationship';
  end if;
  if not exists(select 1 from public.exams
    where id='30000000-0000-4000-8000-000000000090' and revision=1
      and questions='[{"question":"1","part":"a","co":"CO1","max_mark":10}]'::jsonb) then
    raise exception 'PO migration must preserve existing exam mappings';
  end if;
end $$;
delete from public.exams where id='30000000-0000-4000-8000-000000000090';
delete from public.offerings where id='20000000-0000-4000-8000-000000000090';
delete from public.courses where id='10000000-0000-4000-8000-000000000090';
