begin;

create function private.delete_exam(p_exam_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare target public.exams;
begin
  if auth.uid() is null or private.is_admin() or not private.is_teacher() then
    raise exception 'Exam access denied';
  end if;
  select * into target from public.exams where id = p_exam_id for update;
  if target.id is null or not private.can_manage_exam(target.offering_id) then
    raise exception 'Exam access denied';
  end if;
  if exists (
    select 1 from public.courses c
    join public.offerings o on o.course_id = c.id
    where o.id = target.offering_id and c.archived
  ) then
    raise exception 'Course archived';
  end if;
  delete from public.results where exam_id = p_exam_id;
  delete from public.exams where id = p_exam_id;
end $$;
revoke all on function private.delete_exam(uuid) from public;
grant execute on function private.delete_exam(uuid) to authenticated;

create function public.delete_exam(p_exam_id uuid) returns void
language sql security invoker set search_path = '' as $$
  select private.delete_exam(p_exam_id)
$$;
revoke all on function public.delete_exam(uuid) from public;
grant execute on function public.delete_exam(uuid) to authenticated;

create function private.delete_exam_student_results(p_exam_id uuid, p_roll_no text)
returns void language plpgsql security definer set search_path = '' as $$
declare target public.exams;
begin
  if auth.uid() is null or private.is_admin() or not private.is_teacher()
    or p_roll_no is null or length(btrim(p_roll_no)) = 0 then
    raise exception 'Exam access denied';
  end if;
  select * into target from public.exams e
    where e.id = p_exam_id and private.can_manage_exam(e.offering_id)
    for update;
  if target.id is null then raise exception 'Exam access denied'; end if;
  if exists (
    select 1 from public.courses c
    join public.offerings o on o.course_id = c.id
    where o.id = target.offering_id and c.archived
  ) then
    raise exception 'Course archived';
  end if;
  delete from public.results
  where exam_id = p_exam_id and roll_no = btrim(p_roll_no);
end $$;
revoke all on function private.delete_exam_student_results(uuid, text) from public;
grant execute on function private.delete_exam_student_results(uuid, text) to authenticated;

create function public.delete_exam_student_results(p_exam_id uuid, p_roll_no text)
returns void language sql security invoker set search_path = '' as $$
  select private.delete_exam_student_results(p_exam_id, p_roll_no)
$$;
revoke all on function public.delete_exam_student_results(uuid, text) from public;
grant execute on function public.delete_exam_student_results(uuid, text) to authenticated;

commit;
