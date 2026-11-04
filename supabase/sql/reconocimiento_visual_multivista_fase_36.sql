-- ==================================================================================
-- TuriStar Fase 36: Reconocimiento visual con múltiples vistas (embeddings)
--
-- Reemplaza la comparación contra UNA sola foto por un conjunto de vistas de
-- referencia capturadas por el administrador desde distintos ángulos.
-- Cada vista guarda:
--   * "ruta": miniatura JPEG 224x224 en el bucket 'propuestas_lugares'
--             (carpetas existentes desafios/ y marcadores_ar/)
--   * "emb" : vector de características (MobileNetV3-Large, 1280 floats)
--             codificado en base64 (float32 little-endian), ya normalizado.
--
-- La app turística compara la cámara en vivo contra estos vectores en el
-- propio teléfono; no se procesa nada en el servidor.
--
-- El script es idempotente: puede ejecutarse más de una vez sin errores.
-- ==================================================================================

-- 1. Columnas nuevas en desafíos de visita y marcadores AR -------------------------
alter table public.lugares_desafios_fotos
  add column if not exists vistas_referencia jsonb not null default '[]'::jsonb,
  add column if not exists modelo_reconocimiento text;

alter table public.lugares_marcadores_ar
  add column if not exists vistas_referencia jsonb not null default '[]'::jsonb,
  add column if not exists modelo_reconocimiento text;

comment on column public.lugares_desafios_fotos.vistas_referencia is
  'Arreglo [{ruta, emb}] de vistas de referencia para el reconocimiento visual multivista (fase 36).';
comment on column public.lugares_marcadores_ar.vistas_referencia is
  'Arreglo [{ruta, emb}] de vistas de referencia para el reconocimiento visual multivista (fase 36).';
comment on column public.lugares_desafios_fotos.tolerancia_coincidencia is
  'Similitud mínima (0-1) entre la cámara y las vistas de referencia para aceptar el objeto.';
comment on column public.lugares_marcadores_ar.tolerancia_coincidencia is
  'Similitud mínima (0-1) entre la cámara y las vistas de referencia para aceptar el objeto.';

-- La similitud de embeddings usa una escala distinta a la comparación anterior:
-- 0.70 es un buen punto de partida.
alter table public.lugares_desafios_fotos
  alter column tolerancia_coincidencia set default 0.70;
alter table public.lugares_marcadores_ar
  alter column tolerancia_coincidencia set default 0.70;

-- vistas_referencia siempre debe ser un arreglo JSON
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'lugares_desafios_vistas_es_arreglo'
  ) then
    alter table public.lugares_desafios_fotos
      add constraint lugares_desafios_vistas_es_arreglo
      check (jsonb_typeof(vistas_referencia) = 'array');
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'lugares_marcadores_vistas_es_arreglo'
  ) then
    alter table public.lugares_marcadores_ar
      add constraint lugares_marcadores_vistas_es_arreglo
      check (jsonb_typeof(vistas_referencia) = 'array');
  end if;
end $$;

-- 2. Storage: el administrador sube, reemplaza y borra miniaturas de vistas ----------
-- (la lectura pública de desafios/ y marcadores_ar/ ya existe desde la fase 35)
drop policy if exists "vistas_referencia_storage_insert_admin" on storage.objects;
create policy "vistas_referencia_storage_insert_admin" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'propuestas_lugares'
    and (name like 'desafios/%' or name like 'marcadores_ar/%' or name like 'audios_ar/%')
    and (select app_private.is_admin())
  );

drop policy if exists "vistas_referencia_storage_update_admin" on storage.objects;
create policy "vistas_referencia_storage_update_admin" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'propuestas_lugares'
    and (name like 'desafios/%' or name like 'marcadores_ar/%' or name like 'audios_ar/%')
    and (select app_private.is_admin())
  );

drop policy if exists "vistas_referencia_storage_delete_admin" on storage.objects;
create policy "vistas_referencia_storage_delete_admin" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'propuestas_lugares'
    and (name like 'desafios/%' or name like 'marcadores_ar/%' or name like 'audios_ar/%')
    and (select app_private.is_admin())
  );

-- Las audioguías también deben poder leerse desde la app turística
drop policy if exists "audios_ar_storage_select" on storage.objects;
create policy "audios_ar_storage_select" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'propuestas_lugares' and name like 'audios_ar/%');
