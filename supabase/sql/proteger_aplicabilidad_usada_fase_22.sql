-- Impide retirar la aplicabilidad que necesitan propuestas o lugares existentes.
create function app_private.proteger_aplicabilidad_usada()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_codigo text;
begin
  select codigo into v_codigo
  from public.atributos_catalogo where id = old.id_atributo;
  if exists (
    select 1 from public.propuestas_lugares p
    where p.id_categoria = old.id_categoria
      and (p.detalles_extra->'values') ? v_codigo
  ) or exists (
    select 1 from public.lugares_turisticos l
    where l.id_categoria = old.id_categoria
      and (l.detalles_extra->'values') ? v_codigo
  ) then
    raise exception 'La propiedad tiene valores en esta categoría; conserve la relación o prepare una conversión';
  end if;
  return old;
end;
$$;

create trigger proteger_aplicabilidad_usada
before delete on public.atributos_categorias
for each row execute function app_private.proteger_aplicabilidad_usada();
