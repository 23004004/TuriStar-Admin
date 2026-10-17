-- Prueba transaccional: 500 caracteres válidos y 501 rechazados.
begin;

do $test$
declare
  v_categoria_id bigint;
  v_tipo_id bigint;
  v_rechazos integer := 0;
begin
  insert into public.categorias (nombre, descripcion, activa)
  values ('Prueba temporal límite descripción', repeat('a', 500), true)
  returning id into v_categoria_id;

  insert into public.tipos_sitio (id_categoria, etiqueta, descripcion, activo)
  values (v_categoria_id, 'Tipo temporal límite descripción', repeat('b', 500), true)
  returning id into v_tipo_id;

  begin
    update public.categorias set descripcion = repeat('a', 501)
    where id = v_categoria_id;
  exception when check_violation then
    v_rechazos := v_rechazos + 1;
  end;

  begin
    update public.tipos_sitio set descripcion = repeat('b', 501)
    where id = v_tipo_id;
  exception when check_violation then
    v_rechazos := v_rechazos + 1;
  end;

  if v_rechazos <> 2 then
    raise exception 'Se esperaban 2 rechazos por longitud; obtenidos %', v_rechazos;
  end if;
end;
$test$;

rollback;
