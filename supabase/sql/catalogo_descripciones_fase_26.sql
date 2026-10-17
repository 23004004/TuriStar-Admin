-- El límite visible en Gestión se verifica también en la base de datos.
alter table public.categorias
  add constraint categorias_descripcion_500_caracteres
  check (descripcion is null or char_length(descripcion) <= 500);

alter table public.tipos_sitio
  add constraint tipos_sitio_descripcion_500_caracteres
  check (descripcion is null or char_length(descripcion) <= 500);
