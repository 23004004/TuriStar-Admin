-- El retorno preferente de propuestas históricas usa el mismo cupo en curso.
-- Copia de la migración remota cupo_reenvio_preferente_fase_29.

create or replace function public.reenviar_propuesta_lugar(p_propuesta_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_propuesta public.propuestas_lugares%rowtype;
  v_revisor uuid;
  v_activas integer;
  v_reasignar boolean := false;
  v_estado text;
  v_momento timestamptz;
begin
  if auth.uid() is null then raise exception 'Debe iniciar sesión'; end if;
  select * into v_propuesta from public.propuestas_lugares
    where id = p_propuesta_id for update;
  if not found or v_propuesta.autor_id <> auth.uid()
    or v_propuesta.estado <> 'cambios_solicitados' then
    raise exception 'No puede reenviar esta propuesta';
  end if;
  if (select count(*) from public.propuestas_imagenes
      where propuesta_id = p_propuesta_id) not between 1 and 5 then
    raise exception 'La propuesta necesita entre una y cinco imágenes';
  end if;

  if v_propuesta.asignado_a is not null then
    v_estado := 'en_revision';
  else
    -- Solo las propuestas antiguas, que ya estaban libres, usan el retorno previo.
    v_revisor := v_propuesta.ultimo_revisor_id;
    if v_revisor is not null and v_revisor <> v_propuesta.autor_id then
      perform 1 from public.perfiles where id = v_revisor for update;
      if found and exists (
        select 1 from public.perfiles p join public.roles r on r.id = p.id_rol
        where p.id = v_revisor and r.nombre in ('revisor_lugares', 'admin')
      ) then
        select count(*) into v_activas from public.propuestas_lugares
          where asignado_a = v_revisor
            and estado in ('pendiente_revision','en_revision','cambios_solicitados');
        v_reasignar := v_activas < 3;
      end if;
    end if;
    v_estado := case when v_reasignar then 'en_revision'
                     else 'pendiente_revision' end;
  end if;

  update public.propuestas_lugares
    set estado = v_estado,
      asignado_a = case when v_reasignar then v_revisor else asignado_a end,
      asignado_en = case when v_reasignar then now() else asignado_en end,
      actualizado_en = now()
    where id = p_propuesta_id;
  v_momento := clock_timestamp();
  insert into public.propuestas_historial
    (propuesta_id, actor_id, estado_anterior, estado_nuevo, creado_en)
  values (p_propuesta_id, auth.uid(), 'cambios_solicitados',
          'correcciones_enviadas', v_momento);
  insert into public.propuestas_historial
    (propuesta_id, actor_id, estado_anterior, estado_nuevo, creado_en)
  values (p_propuesta_id, auth.uid(), 'correcciones_enviadas',
          v_estado, v_momento + interval '1 microsecond');
  if v_reasignar then
    insert into public.propuestas_asignaciones
      (propuesta_id, actor_id, revisor_anterior_id, revisor_nuevo_id)
    values (p_propuesta_id, auth.uid(), null, v_revisor);
  end if;
end;
$function$;
