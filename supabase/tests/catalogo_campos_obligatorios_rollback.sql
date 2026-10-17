-- Los nombres vacíos no se aceptan y la descripción puede omitirse.
begin;

do $test$
declare
  v_categoria_id bigint;
  v_tipo_id bigint;
  v_rechazos integer := 0;
begin
  insert into public.categorias (nombre, descripcion, activa)
  values ('Categoría temporal requerida', null, true)
  returning id into v_categoria_id;

  insert into public.tipos_sitio (id_categoria, etiqueta, descripcion, activo)
  values (v_categoria_id, 'Tipo temporal requerido', null, true)
  returning id into v_tipo_id;

  if (select descripcion is not null from public.categorias where id = v_categoria_id)
     or (select descripcion is not null from public.tipos_sitio where id = v_tipo_id) then
    raise exception 'La descripción opcional no quedó vacía';
  end if;

  begin
    update public.categorias set nombre = '' where id = v_categoria_id;
  exception when check_violation then v_rechazos := v_rechazos + 1;
  end;
  begin
    update public.categorias set nombre = '   ' where id = v_categoria_id;
  exception when check_violation then v_rechazos := v_rechazos + 1;
  end;
  begin
    update public.categorias set nombre = 'A' where id = v_categoria_id;
  exception when check_violation then v_rechazos := v_rechazos + 1;
  end;
  begin
    update public.tipos_sitio set etiqueta = '' where id = v_tipo_id;
  exception when check_violation then v_rechazos := v_rechazos + 1;
  end;
  begin
    update public.tipos_sitio set etiqueta = '   ' where id = v_tipo_id;
  exception when check_violation then v_rechazos := v_rechazos + 1;
  end;
  begin
    update public.tipos_sitio set etiqueta = 'A' where id = v_tipo_id;
  exception when check_violation then v_rechazos := v_rechazos + 1;
  end;

  if v_rechazos <> 6 then
    raise exception 'Se esperaban 6 rechazos; obtenidos %', v_rechazos;
  end if;
end;
$test$;

rollback;
