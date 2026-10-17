-- Una propuesta finalizada conserva al responsable, sin consumir un cupo.
-- Copia de la migración remota cupo_revisiones_finalizadas_fase_28.

create or replace function public.asignar_propuesta_lugar(
  p_propuesta_id uuid,
  p_revisor_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_destino uuid := coalesce(p_revisor_id, auth.uid());
  v_propuesta public.propuestas_lugares%rowtype;
  v_activas integer;
begin
  if v_actor is null or not app_private.tiene_rol_lugares(array['revisor_lugares','admin']) then
    raise exception 'Sin permiso para revisar propuestas';
  end if;
  if v_destino <> v_actor and not app_private.is_admin() then
    raise exception 'Solo el administrador puede asignar a otra persona';
  end if;
  select * into v_propuesta from public.propuestas_lugares
    where id = p_propuesta_id for update;
  if not found then raise exception 'Propuesta no encontrada'; end if;
  if v_propuesta.estado not in ('pendiente_revision','en_revision','cambios_solicitados') then
    raise exception 'La propuesta no está disponible para asignación';
  end if;
  if v_propuesta.asignado_a = v_destino then return; end if;
  if (v_propuesta.asignado_a is not null or v_propuesta.estado = 'cambios_solicitados')
    and not app_private.is_admin() then
    raise exception 'Solo el administrador puede cambiar esta asignación';
  end if;
  if v_propuesta.autor_id = v_destino then
    raise exception 'No puede revisar su propia propuesta';
  end if;
  perform 1 from public.perfiles p where p.id = v_destino for update;
  if not found or not exists (
    select 1 from public.perfiles p join public.roles r on r.id = p.id_rol
    where p.id = v_destino and r.nombre in ('revisor_lugares','admin')
  ) then
    raise exception 'La cuenta indicada no puede revisar lugares';
  end if;
  select count(*) into v_activas from public.propuestas_lugares
    where asignado_a = v_destino
      and estado in ('pendiente_revision','en_revision','cambios_solicitados');
  if v_activas >= 3 then
    raise exception 'Esta cuenta ya tiene tres revisiones asignadas';
  end if;
  update public.propuestas_lugares
    set estado = case when v_propuesta.estado = 'pendiente_revision'
                     then 'en_revision' else v_propuesta.estado end,
      asignado_a = v_destino, asignado_en = now(),
      ultimo_revisor_id = v_destino, actualizado_en = now()
    where id = p_propuesta_id;
  insert into public.propuestas_asignaciones
    (propuesta_id, actor_id, revisor_anterior_id, revisor_nuevo_id)
  values (p_propuesta_id, v_actor, v_propuesta.asignado_a, v_destino);
  if v_propuesta.estado = 'pendiente_revision' then
    insert into public.propuestas_historial
      (propuesta_id, actor_id, estado_anterior, estado_nuevo)
    values (p_propuesta_id, v_actor, 'pendiente_revision', 'en_revision');
  end if;
end;
$function$;

create or replace function public.desasignar_propuesta_lugar(p_propuesta_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_propuesta public.propuestas_lugares%rowtype;
begin
  if auth.uid() is null or not app_private.is_admin() then
    raise exception 'Solo el administrador puede desasignar una revisión';
  end if;
  select * into v_propuesta from public.propuestas_lugares
    where id = p_propuesta_id for update;
  if not found then raise exception 'Propuesta no encontrada'; end if;
  if v_propuesta.estado not in ('pendiente_revision','en_revision','cambios_solicitados') then
    raise exception 'No se puede desasignar una propuesta finalizada';
  end if;
  if v_propuesta.asignado_a is null then return; end if;
  update public.propuestas_lugares
    set estado = case when estado = 'en_revision'
                     then 'pendiente_revision' else estado end,
      asignado_a = null, asignado_en = null,
      ultimo_revisor_id = case when estado = 'cambios_solicitados'
                              then null else ultimo_revisor_id end,
      actualizado_en = now()
    where id = p_propuesta_id;
  insert into public.propuestas_asignaciones
    (propuesta_id, actor_id, revisor_anterior_id, revisor_nuevo_id)
  values (p_propuesta_id, auth.uid(), v_propuesta.asignado_a, null);
  if v_propuesta.estado = 'en_revision' then
    insert into public.propuestas_historial
      (propuesta_id, actor_id, estado_anterior, estado_nuevo)
    values (p_propuesta_id, auth.uid(), 'en_revision', 'pendiente_revision');
  end if;
end;
$function$;
