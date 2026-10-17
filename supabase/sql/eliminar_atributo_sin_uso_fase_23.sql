-- El administrador puede eliminar una propiedad inactiva sin datos ni referencias.
-- No se concede DELETE directo sobre el catálogo.

create or replace function public.eliminar_atributo_catalogo(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_codigo text;
  v_activo boolean;
begin
  if not app_private.is_admin() then
    raise exception 'Solo un administrador puede eliminar propiedades' using errcode = '42501';
  end if;

  select codigo, activo into v_codigo, v_activo
  from public.atributos_catalogo
  where id = p_id for update;
  if not found then
    raise exception 'La propiedad no existe';
  end if;
  if v_activo then
    raise exception 'Inactiva la propiedad antes de eliminarla';
  end if;
  if exists (
    select 1 from public.propuestas_lugares
    where detalles_extra->'values' ? v_codigo
  ) or exists (
    select 1 from public.lugares_turisticos
    where detalles_extra->'values' ? v_codigo
  ) or exists (
    select 1 from public.atributos_alias where id_atributo = p_id
  ) or exists (
    select 1 from public.sugerencias_atributos where id_atributo_resuelto = p_id
  ) then
    raise exception 'La propiedad tiene datos o referencias y no puede eliminarse';
  end if;

  delete from public.atributos_categorias where id_atributo = p_id;
  delete from public.atributos_catalogo where id = p_id;
end;
$$;

revoke all on function public.eliminar_atributo_catalogo(uuid) from public, anon;
grant execute on function public.eliminar_atributo_catalogo(uuid) to authenticated;
