-- Mantiene alineados el código canónico y el grupo de una propiedad.
create function app_private.validar_grupo_atributo()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if pg_catalog.split_part(new.codigo, '.', 1) <> new.grupo then
    raise exception 'El grupo debe coincidir con el inicio del código';
  end if;
  return new;
end;
$$;

create trigger validar_grupo_atributo
before insert or update on public.atributos_catalogo
for each row execute function app_private.validar_grupo_atributo();
