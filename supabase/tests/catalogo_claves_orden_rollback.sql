-- Ejecutar con el propietario de las tablas. La transacción no conserva filas.
begin;

select set_config('request.jwt.claim.sub', (
  select p.id::text from public.perfiles p
  join public.roles r on r.id = p.id_rol
  where r.nombre = 'admin' and p.desactivado_en is null
  limit 1
), true);
set local role authenticated;

do $$
declare
  v_category_id integer;
  v_category_code text;
  v_second_category_code text;
  v_first_code text;
  v_second_code text;
  v_first_order integer;
  v_second_order integer;
  v_stamp text := substr(md5(clock_timestamp()::text), 1, 8);
begin
  insert into public.categorias (nombre)
    values ('QA Claves ' || v_stamp)
    returning id, codigo into v_category_id, v_category_code;
  if v_category_code <> 'qa_claves_' || v_stamp then
    raise exception 'Código de categoría inesperado: %', v_category_code;
  end if;
  insert into public.categorias (nombre)
    values ('QA Clavés ' || v_stamp)
    returning codigo into v_second_category_code;
  if v_second_category_code <> v_category_code || '_2' then
    raise exception 'No se resolvió la colisión de categorías: %',
      v_second_category_code;
  end if;

  insert into public.tipos_sitio (id_categoria, etiqueta)
    values (v_category_id, 'Río')
    returning codigo, orden into v_first_code, v_first_order;
  insert into public.tipos_sitio (id_categoria, etiqueta)
    values (v_category_id, 'Rio')
    returning codigo, orden into v_second_code, v_second_order;
  if v_first_code <> v_category_code || '.rio'
     or v_second_code <> v_category_code || '.rio_2' then
    raise exception 'Códigos de tipos inesperados: %, %', v_first_code, v_second_code;
  end if;
  if v_first_order <> 1 or v_second_order <> 2 then
    raise exception 'Orden automático inesperado: %, %', v_first_order, v_second_order;
  end if;

  update public.tipos_sitio set etiqueta = 'Río editado'
    where codigo = v_first_code;
  if not exists (select 1 from public.tipos_sitio
                 where codigo = v_first_code and etiqueta = 'Río editado') then
    raise exception 'Editar la etiqueta cambió el código estable';
  end if;
end;
$$;

rollback;
