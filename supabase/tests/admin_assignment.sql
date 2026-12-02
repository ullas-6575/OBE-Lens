-- Admins configure courses and assignments; only assigned teachers write exams/marks.
begin;
create or replace function pg_temp.assert_true(value boolean, message text) returns void
language plpgsql as $$
begin if value is distinct from true then raise exception 'FAILED: %', message; end if; end $$;
create or replace function pg_temp.must_fail(statement text, expected text) returns void
language plpgsql as $$
begin
  begin execute statement;
  exception when others then
    if sqlerrm not ilike '%' || expected || '%' then
      raise exception 'Wrong error: % (expected %)', sqlerrm, expected;
    end if;
    return;
  end;
  raise exception 'FAILED: statement unexpectedly succeeded';
end $$;

insert into auth.users(id, email) values
 ('00000000-0000-4000-8000-000000000090', 'assignment-admin@test.invalid'),
 ('00000000-0000-4000-8000-000000000091', 'assigned-teacher@test.invalid');
update public.profiles set status='approved'
where id in ('00000000-0000-4000-8000-000000000090', '00000000-0000-4000-8000-000000000091');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000090', true);
select set_config('request.jwt.claims', '{"app_metadata":{"role":"admin"}}', true);

create temporary table configured_course as select public.save_course_configuration(
  null, 'FIXED', 'Fixed course', '[{"code":"CO1","description":"","pos":["PO(a)"]}]', false, '3', '2') id;
select pg_temp.assert_true((select count(*)=1 and min(academic_year)='3' and min(term)='2'
  from public.offerings where course_id=(select id from configured_course)), 'Course gets one fixed offering');
select public.save_course_configuration((select id from configured_course), 'FIXED', 'Updated course',
  '[{"code":"CO1","description":"Optional","pos":["PO(a)"]}]', false, '1', '1');
select pg_temp.assert_true((select count(*)=1 and min(academic_year)='3' and min(term)='2'
  from public.offerings where course_id=(select id from configured_course)), 'Edits preserve the fixed offering');
select pg_temp.must_fail($q$select public.save_course_configuration(
  null, 'INVALID', 'Invalid year', '[]', false, '9', '1')$q$, 'Choose a year');
select pg_temp.assert_true(not exists(select 1 from public.courses where code='INVALID'), 'Invalid offering rolls back course creation');

insert into public.teaching_assignments(offering_id, teacher_id)
select id, '00000000-0000-4000-8000-000000000091' from public.offerings
where course_id=(select id from configured_course);
-- Even an approved admin assigned to the course may not act as its teacher.
insert into public.teaching_assignments(offering_id, teacher_id)
select id, '00000000-0000-4000-8000-000000000090' from public.offerings
where course_id=(select id from configured_course);
select pg_temp.assert_true((select not private.can_manage_exam(id) from public.offerings
  where course_id=(select id from configured_course)), 'Admin assignment does not grant exam-write access');
select pg_temp.must_fail($q$insert into public.exams(offering_id, name)
  select id, 'Admin exam' from public.offerings where course_id=(select id from configured_course)$q$, 'row-level security');

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000091', true);
select set_config('request.jwt.claims', '{}', true);
insert into public.exams(id, offering_id, name, required_groups, questions)
select '30000000-0000-4000-8000-000000000090', id, 'Teacher exam', '["1-4"]',
 '[{"question":"1","part":"a","co":"CO1","max_mark":10}]'
from public.offerings where course_id=(select id from configured_course);
update public.exams set name='Configured by teacher'
where id='30000000-0000-4000-8000-000000000090';
select pg_temp.assert_true((select name='Configured by teacher' and revision=2
  from public.exams where id='30000000-0000-4000-8000-000000000090'), 'Assigned teacher can configure an exam');
select pg_temp.must_fail($q$select public.save_course_configuration(
  null, 'FORGED', 'Forbidden', '[]', false, '1', '1')$q$, 'Only administrators');

create temporary table admin_grid as select jsonb_object_agg(q::text, parts) marks from
 (select q, jsonb_object_agg(p, case when q=1 and p='a' then '5' else 'N/A' end) parts
  from generate_series(1,4) q cross join unnest(array['a','b','c','d','e','f','g']) p group by q) s;
select public.save_question_group('30000000-0000-4000-8000-000000000090', 'ROLE-CHECK',
 '40000000-0000-4000-8000-000000000090', '1-4', (select marks from admin_grid), 2);

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000090', true);
select set_config('request.jwt.claims', '{"app_metadata":{"role":"admin"}}', true);
with changed as (update public.exams set name='Forbidden admin edit'
  where id='30000000-0000-4000-8000-000000000090' returning id)
select pg_temp.assert_true((select count(*)=0 from changed), 'Admin cannot update exams');
select pg_temp.must_fail($q$select public.save_question_group(
 '30000000-0000-4000-8000-000000000090', 'ROLE-CHECK',
 '40000000-0000-4000-8000-000000000091', '1-4', (select marks from admin_grid), 2)$q$, 'Exam access denied');
select pg_temp.must_fail($q$select private.save_question_group(
 '30000000-0000-4000-8000-000000000090', 'ROLE-CHECK',
 '40000000-0000-4000-8000-000000000091', '1-4', (select marks from admin_grid), 2, null, null, null)$q$, 'Exam access denied');
select pg_temp.must_fail($q$select public.save_verified_marks(
 '30000000-0000-4000-8000-000000000090', 'ADMIN-LEGACY',
 '40000000-0000-4000-8000-000000000091', '1-4', (select marks from admin_grid), 2)$q$, 'Exam access denied');
select pg_temp.must_fail($q$insert into public.results(exam_id, roll_no, submission_id, table_type, marks, grand_total)
 values ('30000000-0000-4000-8000-000000000090', 'ADMIN-DIRECT',
 '40000000-0000-4000-8000-000000000091', '1-4', (select marks from admin_grid), 0)$q$, 'Exam unavailable');
select pg_temp.must_fail($q$insert into public.results(roll_no, submission_id, table_type, marks, grand_total)
 values ('ADMIN-UNSCOPED', '40000000-0000-4000-8000-000000000092', '1-4', '{}', 0)$q$, 'row-level security');
select pg_temp.assert_true((select count(*)=1 and max(grand_total)=5 from public.results
  where exam_id='30000000-0000-4000-8000-000000000090'), 'Rejected admin writes preserve teacher marks');
select pg_temp.must_fail($q$select public.delete_unused_course((select id from configured_course))$q$, 'has exams');
select pg_temp.assert_true((select count(*)=2 from public.teaching_assignments
  where offering_id in (select id from public.offerings where course_id=(select id from configured_course))),
  'Blocked course deletion preserves assignments');
create temporary table unused_course as select public.save_course_configuration(
  null, 'UNUSED', 'Unused course', '[]', false, '1', '1') id;
insert into public.teaching_assignments(offering_id, teacher_id)
select id, '00000000-0000-4000-8000-000000000091' from public.offerings
where course_id=(select id from unused_course);
select public.delete_unused_course((select id from unused_course));
select pg_temp.assert_true(not exists(select 1 from public.courses where code='UNUSED')
  and not exists(select 1 from public.offerings where course_id=(select id from unused_course)),
  'An unused fixed offering can be deleted with its course');
rollback;
