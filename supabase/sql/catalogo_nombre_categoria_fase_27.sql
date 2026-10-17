-- Alinea la validación de categorías con Gestión y con tipos_sitio.
alter table public.categorias
  add constraint categorias_nombre_valido
  check (char_length(btrim(nombre)) between 2 and 120);
