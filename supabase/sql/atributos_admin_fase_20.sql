-- Alta y edición atómica de propiedades desde TuriStar Gestión.
-- La función usa los permisos y políticas RLS del usuario que la invoca.

grant delete on public.atributos_categorias to authenticated;

create policy atributos_categorias_baja_admin
on public.atributos_categorias for delete to authenticated
using ((select app_private.is_admin()));

create or replace function public.guardar_atributo_catalogo(
  p_id uuid,
  p_codigo text,
  p_etiqueta text,
  p_descripcion text,
  p_grupo text,
  p_tipo_dato text,
  p_configuracion jsonb,
  p_unidad text,
  p_activo boolean,
  p_filtrable boolean,
  p_destacado boolean,
  p_orden integer,
  p_categoria_ids integer[]
) returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
  v_codigo text;
  v_tipo text;
  v_categoria_ids integer[];
  v_opcion text;
  v_opciones text[];
  v_dia text;
begin
  if not app_private.is_admin() then
    raise exception 'Solo un administrador puede guardar propiedades' using errcode = '42501';
  end if;

  if p_codigo is null or p_codigo !~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$'
    or p_etiqueta is null or length(btrim(p_etiqueta)) not between 2 and 120
    or p_grupo is null or p_grupo !~ '^[a-z][a-z0-9_]*$'
    or p_tipo_dato is null or p_tipo_dato not in ('texto','entero','decimal','booleano','opcion_unica','opcion_multiple','url','horario')
    or p_configuracion is null or jsonb_typeof(p_configuracion) <> 'object'
    or p_orden is null or p_orden < 0
    or p_activo is null or p_filtrable is null or p_destacado is null then
    raise exception 'La definición de la propiedad no es válida';
  end if;
  if p_unidad is not null and length(btrim(p_unidad)) > 40 then
    raise exception 'La unidad supera 40 caracteres';
  end if;

  select array_agg(distinct id) into v_categoria_ids
  from unnest(p_categoria_ids) as id;
  if coalesce(cardinality(v_categoria_ids), 0) = 0
    or exists (select 1 from unnest(v_categoria_ids) as id where id is null)
    or (select count(*) from public.categorias c
        where c.id = any(v_categoria_ids) and c.activa and c.codigo is not null)
       <> cardinality(v_categoria_ids) then
    raise exception 'Seleccione al menos una categoría turística activa';
  end if;

  if p_tipo_dato in ('texto','url') then
    if p_configuracion - 'max_length' <> '{}'::jsonb
      or jsonb_typeof(p_configuracion->'max_length') is distinct from 'number'
      or (p_configuracion->>'max_length')::numeric not between 1 and 2000
      or (p_configuracion->>'max_length')::numeric % 1 <> 0 then
      raise exception 'La longitud máxima debe ser un entero entre 1 y 2000';
    end if;
  elsif p_tipo_dato in ('entero','decimal') then
    if p_configuracion - 'min' - 'max' <> '{}'::jsonb
      or (p_configuracion ? 'min' and jsonb_typeof(p_configuracion->'min') <> 'number')
      or (p_configuracion ? 'max' and jsonb_typeof(p_configuracion->'max') <> 'number')
      or ((p_configuracion ? 'min') and (p_configuracion ? 'max')
          and (p_configuracion->>'min')::numeric > (p_configuracion->>'max')::numeric)
      or (p_tipo_dato = 'entero' and
          ((p_configuracion ? 'min' and (p_configuracion->>'min')::numeric % 1 <> 0)
           or (p_configuracion ? 'max' and (p_configuracion->>'max')::numeric % 1 <> 0))) then
      raise exception 'Los límites numéricos no son válidos';
    end if;
  elsif p_tipo_dato in ('opcion_unica','opcion_multiple') then
    if p_configuracion - 'opciones' - 'etiquetas' <> '{}'::jsonb
      or jsonb_typeof(p_configuracion->'opciones') is distinct from 'array'
      or jsonb_array_length(p_configuracion->'opciones') = 0
      or jsonb_typeof(p_configuracion->'etiquetas') is distinct from 'object' then
      raise exception 'Configure al menos una opción y sus etiquetas';
    end if;
    select array_agg(value #>> '{}') into v_opciones
    from jsonb_array_elements(p_configuracion->'opciones') as value;
    if cardinality(v_opciones) <> (select count(distinct x) from unnest(v_opciones) as x) then
      raise exception 'Las opciones no pueden repetirse';
    end if;
    foreach v_opcion in array v_opciones loop
      if v_opcion !~ '^[a-z][a-z0-9_]*$'
        or length(btrim(coalesce(p_configuracion->'etiquetas'->>v_opcion,''))) < 2 then
        raise exception 'Cada opción necesita un código y una etiqueta válidos';
      end if;
    end loop;
  elsif p_tipo_dato = 'horario' then
    if p_configuracion - 'dias' <> '{}'::jsonb
      or jsonb_typeof(p_configuracion->'dias') is distinct from 'array' then
      raise exception 'Configure los días del horario';
    end if;
    for v_dia in select jsonb_array_elements_text(p_configuracion->'dias') loop
      if v_dia not in ('lun','mar','mie','jue','vie','sab','dom') then
        raise exception 'El horario contiene un día no admitido';
      end if;
    end loop;
  elsif p_configuracion <> '{}'::jsonb then
    raise exception 'La propiedad booleana no admite configuración';
  end if;

  if p_id is null then
    insert into public.atributos_catalogo
      (codigo,etiqueta,descripcion,grupo,tipo_dato,configuracion,unidad,
       activo,filtrable,destacado,orden)
    values
      (p_codigo,btrim(p_etiqueta),nullif(btrim(p_descripcion),''),p_grupo,
       p_tipo_dato,p_configuracion,nullif(btrim(p_unidad),''),
       p_activo,p_filtrable,p_destacado,p_orden)
    returning id into v_id;
  else
    select codigo,tipo_dato into v_codigo,v_tipo
    from public.atributos_catalogo where id = p_id for update;
    if not found then raise exception 'La propiedad no existe'; end if;
    if v_codigo <> p_codigo or v_tipo <> p_tipo_dato then
      raise exception 'El código y el tipo de dato no pueden cambiar';
    end if;
    update public.atributos_catalogo set
      etiqueta=btrim(p_etiqueta),descripcion=nullif(btrim(p_descripcion),''),
      grupo=p_grupo,configuracion=p_configuracion,
      unidad=nullif(btrim(p_unidad),''),activo=p_activo,
      filtrable=p_filtrable,destacado=p_destacado,orden=p_orden
    where id=p_id;
    v_id := p_id;
  end if;

  delete from public.atributos_categorias
  where id_atributo=v_id and not (id_categoria = any(v_categoria_ids));
  insert into public.atributos_categorias (id_atributo,id_categoria,orden)
  select v_id,id,p_orden from unnest(v_categoria_ids) as id
  on conflict (id_atributo,id_categoria)
  do update set orden=excluded.orden;
  return v_id;
end;
$$;

revoke all on function public.guardar_atributo_catalogo(
  uuid,text,text,text,text,text,jsonb,text,boolean,boolean,boolean,integer,integer[]
) from public, anon;
grant execute on function public.guardar_atributo_catalogo(
  uuid,text,text,text,text,text,jsonb,text,boolean,boolean,boolean,integer,integer[]
) to authenticated;
