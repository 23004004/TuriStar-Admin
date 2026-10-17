-- Prueba repetible. Los INSERT y las asignaciones se revierten en una
-- subtransacción, incluso si una comprobación falla.
do $test$
declare
  v_source public.propuestas_lugares%rowtype;
  v_account uuid;
  v_id uuid;
  v_count integer;
  v_index integer;
begin
  select * into v_source from public.propuestas_lugares
  where estado = 'aprobada_publicada' and asignado_a is not null
    and autor_id <> asignado_a
  limit 1;
  if not found then
    raise exception 'Falta una propuesta publicada asignada de prueba';
  end if;
  v_account := v_source.asignado_a;
  select count(*) into v_count from public.propuestas_lugares
  where asignado_a = v_account
    and estado in ('pendiente_revision','en_revision','cambios_solicitados');
  if v_count <> 0 then
    raise exception 'Esta prueba requiere una cuenta sin revisiones en curso';
  end if;

  begin
    perform set_config('request.jwt.claim.sub', v_account::text, true);
    for v_index in 1..4 loop
      insert into public.propuestas_lugares
        (autor_id,id_categoria,nombre,descripcion_breve,departamento,
         municipio,coordenadas,tipos_codigos,detalles_extra,fuente,
         codigo_departamento,estado)
      values
        (v_source.autor_id,v_source.id_categoria,
         '__prueba_cupo_final__' || v_index,
         v_source.descripcion_breve,v_source.departamento,
         v_source.municipio,v_source.coordenadas,v_source.tipos_codigos,
         v_source.detalles_extra,v_source.fuente,
         v_source.codigo_departamento,'pendiente_revision')
      returning id into v_id;

      if v_index <= 3 then
        perform public.asignar_propuesta_lugar(v_id,v_account);
        if not exists (
          select 1 from public.propuestas_lugares
          where id = v_id and asignado_a = v_account and estado = 'en_revision'
        ) then
          raise exception 'La asignación % no quedó en revisión', v_index;
        end if;
      else
        begin
          perform public.asignar_propuesta_lugar(v_id,v_account);
          raise exception 'Se permitió una cuarta revisión en curso';
        exception when others then
          if sqlerrm <> 'Esta cuenta ya tiene tres revisiones asignadas' then
            raise;
          end if;
        end;
      end if;
    end loop;
    raise exception '__revertir_prueba__';
  exception when others then
    if sqlerrm <> '__revertir_prueba__' then raise; end if;
  end;

  if exists (
    select 1 from public.propuestas_lugares
    where nombre in (
      '__prueba_cupo_final__1', '__prueba_cupo_final__2',
      '__prueba_cupo_final__3', '__prueba_cupo_final__4'
    )
  ) then
    raise exception 'Quedaron propuestas temporales';
  end if;
  if not exists (
    select 1 from public.propuestas_lugares
    where id = v_source.id and asignado_a = v_account
      and estado = 'aprobada_publicada'
  ) then
    raise exception 'Cambió la propuesta publicada original';
  end if;
end;
$test$;
