-- Catálogo: impacto completo para administradores y bajas condicionadas.
grant delete on public.categorias, public.tipos_sitio to authenticated;

create policy lugares_tipos_lectura_admin
  on public.lugares_tipos for select to authenticated
  using ((select app_private.is_admin()));

create policy tipos_baja_admin
  on public.tipos_sitio for delete to authenticated
  using (
    (select app_private.is_admin())
    and not activo
    and not exists (
      select 1 from public.lugares_tipos lt where lt.id_tipo = tipos_sitio.id
    )
    and not exists (
      select 1 from public.propuestas_lugares p
      where p.tipos_codigos @> array[tipos_sitio.codigo]
    )
  );

create policy categorias_baja_admin
  on public.categorias for delete to authenticated
  using (
    (select app_private.is_admin())
    and codigo is not null
    and not exists (
      select 1 from public.tipos_sitio t where t.id_categoria = categorias.id
    )
    and not exists (
      select 1 from public.lugares_turisticos l where l.id_categoria = categorias.id
    )
    and not exists (
      select 1 from public.propuestas_lugares p where p.id_categoria = categorias.id
    )
    and not exists (
      select 1 from public.atributos_categorias a where a.id_categoria = categorias.id
    )
    and not exists (
      select 1 from public.sugerencias_atributos s where s.id_categoria = categorias.id
    )
  );

create index if not exists tipos_sitio_categoria_idx
  on public.tipos_sitio (id_categoria);
create index if not exists sugerencias_atributos_categoria_idx
  on public.sugerencias_atributos (id_categoria);
create index if not exists propuestas_tipos_codigos_idx
  on public.propuestas_lugares using gin (tipos_codigos);
