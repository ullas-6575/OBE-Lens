-- Seed old PO codes just before the migration to verify real upgrade behavior.
insert into public.courses(id, code, title, outcomes) values
 ('10000000-0000-4000-8000-000000000090', 'LEGACY-PO', 'Legacy course',
  '[{"code":"CO1","description":"Keep this statement","pos":["PO1","PO2","PO3","PO4","PO5","PO6","PO7","PO8","PO9","PO10","PO11","PO12"]},
    {"code":"CO2","description":"Keep this too","pos":[]}]');
insert into public.offerings(id, course_id, academic_year, term) values
 ('20000000-0000-4000-8000-000000000090', '10000000-0000-4000-8000-000000000090', '2026', '1');
insert into public.exams(id, offering_id, name, required_groups, questions) values
 ('30000000-0000-4000-8000-000000000090', '20000000-0000-4000-8000-000000000090', 'Legacy exam', '["1-4"]',
  '[{"question":"1","part":"a","co":"CO1","max_mark":10}]');
