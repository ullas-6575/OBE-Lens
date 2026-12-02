begin;

-- Administrators retain read access; exam writes belong to assigned teachers.
create function private.can_manage_exam(p_offering uuid) returns boolean
language sql stable security invoker set search_path = '' as $$
  select not private.is_admin() and private.is_teacher() and exists (
    select 1 from public.teaching_assignments
    where offering_id = p_offering and teacher_id = (select auth.uid()))
$$;
revoke all on function private.can_manage_exam(uuid) from public;
grant execute on function private.can_manage_exam(uuid) to authenticated;

drop policy exams_insert on public.exams;
drop policy exams_update on public.exams;
create policy exams_insert on public.exams for insert to authenticated
  with check (private.can_manage_exam(offering_id));
create policy exams_update on public.exams for update to authenticated
  using (private.can_manage_exam(offering_id))
  with check (private.can_manage_exam(offering_id));

drop policy results_insert on public.results;
create policy results_insert on public.results for insert to authenticated with check (
  teacher_id = (select auth.uid())
  and not (select private.is_admin()) and (select private.is_teacher())
  and (exam_id is null or exists (
    select 1 from public.exams e where e.id = results.exam_id
      and private.can_manage_exam(e.offering_id))));

-- Save a course and provision its initial offering in the same transaction.
-- Existing offerings, assignments and exam history are never replaced.
create function public.save_course_configuration(
  p_course_id uuid, p_code text, p_title text, p_outcomes jsonb,
  p_archived boolean, p_year text default '1', p_term text default '1'
) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare saved_id uuid;
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Only administrators can configure courses';
  end if;
  if p_course_id is null then
    insert into public.courses(code, title, outcomes, archived)
    values (btrim(p_code), btrim(p_title), p_outcomes, p_archived)
    returning id into saved_id;
  else
    update public.courses set code=btrim(p_code), title=btrim(p_title),
      outcomes=p_outcomes, archived=p_archived
    where id=p_course_id returning id into saved_id;
    if saved_id is null then raise exception 'Course not found or access denied'; end if;
  end if;
  if not exists(select 1 from public.offerings where course_id=saved_id) then
    if p_year is null or p_year !~ '^[1-4]$'
      or p_term is null or p_term !~ '^[1-2]$' then
      raise exception 'Choose a year from 1 to 4 and term from 1 to 2';
    end if;
    insert into public.offerings(course_id, academic_year, term)
    values (saved_id, p_year, p_term);
  end if;
  return saved_id;
end $$;
revoke all on function public.save_course_configuration(uuid, text, text, jsonb, boolean, text, text) from public;
grant execute on function public.save_course_configuration(uuid, text, text, jsonb, boolean, text, text) to authenticated;

-- An unused fixed offering must not prevent deleting a course without exam history.
grant delete on public.offerings to authenticated;
create policy offerings_delete on public.offerings for delete to authenticated
  using ((select private.is_admin()));
create function public.delete_unused_course(p_course_id uuid) returns void
language plpgsql security invoker set search_path = '' as $$
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Only administrators can delete courses';
  end if;
  perform 1 from public.courses where id=p_course_id for update;
  if not found then raise exception 'Course not found or access denied'; end if;
  if exists(select 1 from public.exams e join public.offerings o on o.id=e.offering_id
    where o.course_id=p_course_id) then
    raise exception 'This course has exams and cannot be deleted';
  end if;
  delete from public.teaching_assignments where offering_id in (
    select id from public.offerings where course_id=p_course_id);
  delete from public.offerings where course_id=p_course_id;
  delete from public.courses where id=p_course_id;
end $$;
revoke all on function public.delete_unused_course(uuid) from public;
grant execute on function public.delete_unused_course(uuid) to authenticated;

-- The private marks RPC also enforces the role before its privileged writes.
create or replace function private.save_question_group(
  p_exam_id uuid,
  p_roll_no text,
  p_submission_id uuid,
  p_table_type text,
  p_marks jsonb,
  p_exam_revision integer,
  p_result_id uuid,
  p_result_revision integer,
  p_selected_questions text[]
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  e public.exams;
  saved public.results;
  answer uuid;
  selected text[];
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  if private.is_admin() or not private.is_teacher() then
    raise exception 'Exam access denied';
  end if;
  select * into e from public.exams
  where id = p_exam_id and private.can_manage_exam(offering_id)
  for share;
  if e.id is null then raise exception 'Exam access denied'; end if;
  if p_roll_no is null or length(btrim(p_roll_no)) = 0 then
    raise exception 'Student roll number is required';
  end if;
  if p_table_type is null or p_table_type not in ('1-4', '5-8') then
    raise exception 'Invalid question group';
  end if;

  selected := private.counted_questions(p_exam_id, p_table_type, p_marks, p_selected_questions);

  -- Serialize matching uploads even when no result row exists yet.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    p_exam_id::text || ':' || btrim(p_roll_no) || ':' || p_table_type, 0));

  select * into saved from public.results
  where teacher_id = auth.uid() and submission_id = p_submission_id;
  if saved.id is not null then
    if saved.exam_id = p_exam_id and saved.roll_no = btrim(p_roll_no)
      and saved.table_type = p_table_type and saved.marks = p_marks
      and saved.selected_questions is not distinct from selected then
      return jsonb_build_object('status', 'saved', 'id', saved.id);
    end if;
    raise exception 'Submission already saved with different values';
  end if;
  if e.revision is distinct from p_exam_revision then
    raise exception 'Exam changed. Reopen the exam before saving';
  end if;

  select * into saved from public.results
  where exam_id = p_exam_id and roll_no = btrim(p_roll_no)
    and table_type = p_table_type
  for update;
  if saved.id is not null then
    -- A retry after a lost replacement response must not add another revision.
    if saved.id = p_result_id and saved.revision = p_result_revision + 1
      and saved.marks = p_marks
      and saved.selected_questions is not distinct from selected then
      return jsonb_build_object('status', 'saved', 'id', saved.id);
    end if;
    if saved.id is distinct from p_result_id
      or saved.revision is distinct from p_result_revision then
      return jsonb_build_object('status', 'conflict', 'previous', to_jsonb(saved));
    end if;
    update public.results set marks = p_marks, selected_questions = selected, grand_total = 0
    where id = saved.id returning id into answer;
  else
    if p_result_id is not null then
      raise exception 'Previous result no longer exists. Reload before saving';
    end if;
    insert into public.results(exam_id, teacher_id, roll_no, submission_id,
                               table_type, marks, selected_questions, grand_total)
    values (p_exam_id, auth.uid(), btrim(p_roll_no), p_submission_id,
            p_table_type, p_marks, selected, 0)
    returning id into answer;
  end if;
  return jsonb_build_object('status', 'saved', 'id', answer);
end $$;

revoke all on function private.save_question_group(uuid, text, uuid, text, jsonb, integer, uuid, integer, text[]) from public;
grant execute on function private.save_question_group(uuid, text, uuid, text, jsonb, integer, uuid, integer, text[]) to authenticated;

commit;
