-- Prueba reversible del retorno preferente de propuestas históricas.
do $test$
declare
  v_source public.propuestas_lugares%rowtype;
  v_reviewer uuid;
  v_first uuid;
  v_second uuid;
  v_other uuid;
  v_index integer;
  v_count integer;
begin
  select * into v_source from public.propuestas_lugares
  where estado = 'aprobada_publicada' and asignado_a is not null
    and autor_id <> asignado_a
  limit 1;
  if not found then
    raise exception 'Falta una propuesta publicada asignada de prueba';
  end if;
  if not exists (
    select 1 from public.propuestas_imagenes where propuesta_id = v_source.id
  ) then
    raise exception 'Falta una imagen existente para la prueba';
  end if;
  v_reviewer := v_source.asignado_a;
  select count(*) into v_count from public.propuestas_lugares
  where asignado_a = v_reviewer
    and estado in ('pendiente_revision','en_revision','cambios_solicitados');
  if v_count <> 0 then
    raise exception 'Esta prueba requiere un revisor sin revisiones en curso';
  end if;

  begin
    perform set_config('request.jwt.claim.sub', v_source.autor_id::text, true);
    insert into public.propuestas_lugares
      (autor_id,id_categoria,nombre,descripcion_breve,departamento,
       municipio,coordenadas,tipos_codigos,detalles_extra,fuente,
       codigo_departamento,estado,ultimo_revisor_id)
    values
      (v_source.autor_id,v_source.id_categoria,'__prueba_reenvio_cupo__1',
       v_source.descripcion_breve,v_source.departamento,v_source.municipio,
       v_source.coordenadas,v_source.tipos_codigos,v_source.detalles_extra,
       v_source.fuente,v_source.codigo_departamento,'cambios_solicitados',
       v_reviewer)
    returning id into v_first;
    update public.propuestas_imagenes set propuesta_id = v_first
    where id = (
      select id from public.propuestas_imagenes
      where propuesta_id = v_source.id order by orden limit 1
    );
    perform public.reenviar_propuesta_lugar(v_first);
    if not exists (
      select 1 from public.propuestas_lugares
      where id = v_first and estado = 'en_revision' and asignado_a = v_reviewer
    ) then
      raise exception 'La propuesta no volvió al revisor con cupo libre';
    end if;

    for v_index in 2..3 loop
      insert into public.propuestas_lugares
        (autor_id,id_categoria,nombre,descripcion_breve,departamento,
         municipio,coordenadas,tipos_codigos,detalles_extra,fuente,
         codigo_departamento,estado,asignado_a,asignado_en,ultimo_revisor_id)
      values
        (v_source.autor_id,v_source.id_categoria,
         '__prueba_reenvio_cupo__' || v_index,
         v_source.descripcion_breve,v_source.departamento,v_source.municipio,
         v_source.coordenadas,v_source.tipos_codigos,v_source.detalles_extra,
         v_source.fuente,v_source.codigo_departamento,'en_revision',
         v_reviewer,now(),v_reviewer)
      returning id into v_other;
    end loop;

    insert into public.propuestas_lugares
      (autor_id,id_categoria,nombre,descripcion_breve,departamento,
       municipio,coordenadas,tipos_codigos,detalles_extra,fuente,
       codigo_departamento,estado,ultimo_revisor_id)
    values
      (v_source.autor_id,v_source.id_categoria,'__prueba_reenvio_cupo__4',
       v_source.descripcion_breve,v_source.departamento,v_source.municipio,
       v_source.coordenadas,v_source.tipos_codigos,v_source.detalles_extra,
       v_source.fuente,v_source.codigo_departamento,'cambios_solicitados',
       v_reviewer)
    returning id into v_second;
    update public.propuestas_imagenes set propuesta_id = v_second
    where id = (
      select id from public.propuestas_imagenes
      where propuesta_id = v_first order by orden limit 1
    );
    perform public.reenviar_propuesta_lugar(v_second);
    if not exists (
      select 1 from public.propuestas_lugares
      where id = v_second and estado = 'pendiente_revision' and asignado_a is null
    ) then
      raise exception 'La propuesta se asignó pese a los tres cupos ocupados';
    end if;
    raise exception '__revertir_prueba__';
  exception when others then
    if sqlerrm <> '__revertir_prueba__' then raise; end if;
  end;

  if exists (
    select 1 from public.propuestas_lugares
    where nombre in (
      '__prueba_reenvio_cupo__1', '__prueba_reenvio_cupo__2',
      '__prueba_reenvio_cupo__3', '__prueba_reenvio_cupo__4'
    )
  ) then
    raise exception 'Quedaron propuestas temporales';
  end if;
end;
$test$;
