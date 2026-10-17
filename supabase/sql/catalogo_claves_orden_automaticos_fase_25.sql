-- Genera códigos estables y el siguiente orden de tipos al crear registros.
-- La interfaz envía nombres, nunca códigos ni posiciones manuales.
create or replace function app_private.preparar_alta_catalogo()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_base text;
  v_candidate text;
  v_prefix text;
  v_suffix integer := 2;
  v_category_active boolean;
begin
  if tg_table_name = 'categorias' then
    perform pg_catalog.pg_advisory_xact_lock(20261015, 0);
    if new.codigo is null then
      v_base := pg_catalog.btrim(pg_catalog.regexp_replace(
        pg_catalog.translate(pg_catalog.lower(new.nombre),
          'áàäâéèëêíìïîóòöôúùüûñ', 'aaaaeeeeiiiioooouuuun'),
        '[^a-z0-9]+', '_', 'g'), '_');
      v_base := pg_catalog.left(v_base, 60);
      if v_base = '' then
        raise exception 'El nombre debe contener letras o números para generar su código';
      end if;
      if v_base !~ '^[a-z]' then v_base := 'c_' || v_base; end if;
      v_candidate := v_base;
      while exists (select 1 from public.categorias c where c.codigo = v_candidate) loop
        v_candidate := v_base || '_' || v_suffix;
        v_suffix := v_suffix + 1;
      end loop;
      new.codigo := v_candidate;
    end if;
  elsif tg_table_name = 'tipos_sitio' then
    perform pg_catalog.pg_advisory_xact_lock(20261015, new.id_categoria);
    select c.codigo, c.activa into v_prefix, v_category_active
      from public.categorias c where c.id = new.id_categoria for share;
    if v_prefix is null or not coalesce(v_category_active, false) then
      raise exception 'La categoría debe estar activa y tener código';
    end if;
    if new.codigo is null then
      v_base := pg_catalog.btrim(pg_catalog.regexp_replace(
        pg_catalog.translate(pg_catalog.lower(new.etiqueta),
          'áàäâéèëêíìïîóòöôúùüûñ', 'aaaaeeeeiiiioooouuuun'),
        '[^a-z0-9]+', '_', 'g'), '_');
      v_base := pg_catalog.left(v_base, 60);
      if v_base = '' then
        raise exception 'La etiqueta debe contener letras o números para generar su código';
      end if;
      if v_base !~ '^[a-z]' then v_base := 't_' || v_base; end if;
      v_candidate := v_prefix || '.' || v_base;
      while exists (select 1 from public.tipos_sitio t where t.codigo = v_candidate) loop
        v_candidate := v_prefix || '.' || v_base || '_' || v_suffix;
        v_suffix := v_suffix + 1;
      end loop;
      new.codigo := v_candidate;
    end if;
    select coalesce(max(t.orden), 0) + 1 into new.orden
      from public.tipos_sitio t where t.id_categoria = new.id_categoria;
  end if;
  return new;
end;
$function$;

drop trigger if exists preparar_alta_categoria on public.categorias;
create trigger preparar_alta_categoria
before insert on public.categorias
for each row execute function app_private.preparar_alta_catalogo();

drop trigger if exists preparar_alta_tipo on public.tipos_sitio;
create trigger preparar_alta_tipo
before insert on public.tipos_sitio
for each row execute function app_private.preparar_alta_catalogo();
