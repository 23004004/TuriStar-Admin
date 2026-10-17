-- Pruebas de integración reversibles. Ejecutar con el propietario de las tablas.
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
  v_id uuid;
  v_categories integer[];
  v_count integer;
  v_used public.atributos_catalogo%rowtype;
  v_used_categories integer[];
  v_used_category integer;
  v_remaining_categories integer[];
begin
  select array_agg(id order by id) into v_categories
  from (select id from public.categorias
        where codigo is not null and activa order by id limit 2) c;
  if cardinality(v_categories) <> 2 then
    raise exception 'Se requieren dos categorías activas para la prueba';
  end if;

  v_id := public.guardar_atributo_catalogo(
    null,'prueba_gestion.campo_reversible','Campo reversible',
    'Prueba temporal','prueba_gestion','texto','{"max_length": 100}'::jsonb,
    null,false,false,false,9,v_categories
  );
  select count(*) into v_count from public.atributos_categorias
  where id_atributo = v_id;
  if v_count <> 2 then raise exception 'El alta no vinculó ambas categorías'; end if;

  perform public.guardar_atributo_catalogo(
    v_id,'prueba_gestion.campo_reversible','Campo editado',
    'Descripción editada','prueba_gestion','texto','{"max_length": 150}'::jsonb,
    'km',true,true,true,3,array[v_categories[1]]
  );
  select count(*) into v_count from public.atributos_categorias
  where id_atributo = v_id;
  if v_count <> 1 then raise exception 'La edición no retiró la categoría'; end if;
  if not exists (select 1 from public.atributos_catalogo
      where id = v_id and etiqueta = 'Campo editado' and unidad = 'km'
        and activo and filtrable and destacado and orden = 3) then
    raise exception 'La edición no guardó los campos';
  end if;
  if not exists (select 1 from public.catalogo_cambios
      where tabla = 'atributos_catalogo' and despues->>'id' = v_id::text) then
    raise exception 'Falta auditoría de la propiedad';
  end if;

  begin
    perform public.guardar_atributo_catalogo(
      v_id,'prueba_gestion.otro_codigo','Campo editado',null,
      'prueba_gestion','texto','{"max_length": 150}'::jsonb,
      null,true,false,false,0,array[v_categories[1]]
    );
    raise exception 'Se permitió cambiar el código';
  exception when others then
    if sqlerrm not like 'El código y el tipo de dato no pueden cambiar%' then raise; end if;
  end;

  begin
    perform public.guardar_atributo_catalogo(
      null,'prueba_gestion.sin_categoria','Sin categoría',null,
      'prueba_gestion','booleano','{}'::jsonb,
      null,false,false,false,0,array[]::integer[]
    );
    raise exception 'Se permitió crear sin categoría';
  exception when others then
    if sqlerrm not like 'Seleccione al menos una categoría turística activa%' then raise; end if;
  end;

  begin
    perform public.guardar_atributo_catalogo(
      null,'prueba_gestion.mal_configurada','Mal configurada',null,
      'prueba_gestion','opcion_unica',
      '{"opciones": ["uno"], "etiquetas": {}}'::jsonb,
      null,false,false,false,0,array[v_categories[1]]
    );
    raise exception 'Se permitió una opción sin etiqueta';
  exception when others then
    if sqlerrm not like 'Cada opción necesita un código y una etiqueta válidos%' then raise; end if;
  end;

  begin
    perform public.guardar_atributo_catalogo(
      null,'prueba_gestion.grupo_incorrecto','Grupo incorrecto',null,
      'otro_grupo','booleano','{}'::jsonb,
      null,false,false,false,0,array[v_categories[1]]
    );
    raise exception 'Se permitió un grupo distinto del código';
  exception when others then
    if sqlerrm not like 'El grupo debe coincidir con el inicio del código%' then raise; end if;
  end;

  select * into v_used from public.atributos_catalogo
  where codigo = 'acceso.indicaciones';
  select array_agg(id_categoria) into v_used_categories
  from public.atributos_categorias where id_atributo = v_used.id;
  begin
    perform public.guardar_atributo_catalogo(
      v_used.id,v_used.codigo,v_used.etiqueta,v_used.descripcion,
      v_used.grupo,v_used.tipo_dato,'{"max_length": 1999}'::jsonb,
      v_used.unidad,v_used.activo,v_used.filtrable,v_used.destacado,
      v_used.orden,v_used_categories
    );
    raise exception 'Se permitió cambiar la configuración de una propiedad usada';
  exception when others then
    if sqlerrm not like 'La configuración de una propiedad usada requiere nueva clave o conversión%' then raise; end if;
  end;

  select ac.id_categoria into v_used_category
  from public.atributos_categorias ac
  where ac.id_atributo = v_used.id and (
    exists (select 1 from public.propuestas_lugares p
      where p.id_categoria = ac.id_categoria
        and (p.detalles_extra->'values') ? v_used.codigo)
    or exists (select 1 from public.lugares_turisticos l
      where l.id_categoria = ac.id_categoria
        and (l.detalles_extra->'values') ? v_used.codigo)
  ) limit 1;
  if v_used_category is null then
    raise exception 'Falta una categoría usada para la prueba';
  end if;
  select array_agg(id) into v_remaining_categories
  from unnest(v_used_categories) as id where id <> v_used_category;
  begin
    perform public.guardar_atributo_catalogo(
      v_used.id,v_used.codigo,v_used.etiqueta,v_used.descripcion,
      v_used.grupo,v_used.tipo_dato,v_used.configuracion,
      v_used.unidad,v_used.activo,v_used.filtrable,v_used.destacado,
      v_used.orden,v_remaining_categories
    );
    raise exception 'Se permitió retirar una categoría con valores';
  exception when others then
    if sqlerrm not like 'La propiedad tiene valores en esta categoría%' then raise; end if;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', (
  select p.id::text from public.perfiles p
  join public.roles r on r.id = p.id_rol
  where r.nombre <> 'admin' and p.desactivado_en is null
  limit 1
), true);

do $$
declare
  v_category integer;
begin
  select id into v_category from public.categorias
  where codigo is not null and activa limit 1;
  begin
    perform public.guardar_atributo_catalogo(
      null,'prueba_gestion.no_autorizada','No autorizada',null,
      'prueba_gestion','booleano','{}'::jsonb,
      null,false,false,false,0,array[v_category]
    );
    raise exception 'Se permitió crear sin rol administrador';
  exception when others then
    if sqlerrm not like 'Solo un administrador puede guardar propiedades%' then raise; end if;
  end;
end;
$$;

rollback;

select count(*) as propiedades_temporales_restantes
from public.atributos_catalogo where codigo like 'prueba_gestion.%';
