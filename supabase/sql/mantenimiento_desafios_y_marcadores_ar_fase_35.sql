-- Fase 35: Desafíos fotográficos AR para comprobación de visitas y Marcadores Interactivos AR con Audioguías
-- Habilita y estructura:
-- 1. Desafío fotográfico obligatorio cuando se activa 'requiere_verificacion_foto' en lugares_turisticos.
-- 2. Marcadores y puntos de interés de Realidad Aumentada (AR) independientes con texto informativo y audioguías MP3.
-- 3. Políticas de seguridad RLS y permisos para administradores y turistas.

-- 1. Ampliar y asegurar columnas en 'lugares_desafios_fotos' (Desafíos de comprobación de visita)
create table if not exists public.lugares_desafios_fotos (
  id uuid primary key default gen_random_uuid(),
  id_lugar uuid not null references public.lugares_turisticos(id) on delete cascade,
  titulo text not null,
  descripcion text not null,
  pista text,
  icono text not null default 'camera_alt',
  orden integer not null default 1,
  activo boolean not null default true,
  creado_en timestamptz not null default now()
);

alter table public.lugares_desafios_fotos
  add column if not exists foto_referencia_url text,
  add column if not exists es_ar boolean not null default true,
  add column if not exists tolerancia_coincidencia numeric not null default 0.80,
  add column if not exists es_desafio_visita boolean not null default true;

create index if not exists lugares_desafios_lugar_visita_idx
  on public.lugares_desafios_fotos (id_lugar, orden) where activo;

-- 2. Tabla para Marcadores / Puntos de Interés de Realidad Aumentada (AR) con Audioguías
create table if not exists public.lugares_marcadores_ar (
  id uuid primary key default gen_random_uuid(),
  id_lugar uuid not null references public.lugares_turisticos(id) on delete cascade,
  titulo text not null,
  descripcion text not null,
  foto_referencia_url text not null,
  audio_url text,
  tolerancia_coincidencia numeric not null default 0.80,
  icono text not null default 'view_in_ar',
  orden integer not null default 1,
  activo boolean not null default true,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

create index if not exists lugares_marcadores_ar_lugar_idx
  on public.lugares_marcadores_ar (id_lugar, orden) where activo;

-- 3. Permisos y RLS
alter table public.lugares_desafios_fotos enable row level security;
alter table public.lugares_marcadores_ar enable row level security;

grant select, insert, update, delete on public.lugares_desafios_fotos to authenticated;
grant select on public.lugares_desafios_fotos to anon;

grant select, insert, update, delete on public.lugares_marcadores_ar to authenticated;
grant select on public.lugares_marcadores_ar to anon;

-- Políticas para lugares_desafios_fotos:
-- A. Administradores pueden gestionar desafíos
do $$
begin
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'public' 
      and tablename = 'lugares_desafios_fotos' 
      and policyname = 'lugares_desafios_gestion_admin'
  ) then
    create policy lugares_desafios_gestion_admin
      on public.lugares_desafios_fotos for all to authenticated
      using ((select app_private.is_admin()))
      with check ((select app_private.is_admin()));
  end if;
end $$;

-- B. Lectura pública de desafíos activos
do $$
begin
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'public' 
      and tablename = 'lugares_desafios_fotos' 
      and policyname = 'lugares_desafios_fotos_lectura'
  ) then
    create policy lugares_desafios_fotos_lectura
      on public.lugares_desafios_fotos for select to anon, authenticated
      using (activo);
  end if;
end $$;

-- Políticas para lugares_marcadores_ar:
-- A. Administradores pueden gestionar marcadores AR
do $$
begin
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'public' 
      and tablename = 'lugares_marcadores_ar' 
      and policyname = 'lugares_marcadores_gestion_admin'
  ) then
    create policy lugares_marcadores_gestion_admin
      on public.lugares_marcadores_ar for all to authenticated
      using ((select app_private.is_admin()))
      with check ((select app_private.is_admin()));
  end if;
end $$;

-- B. Lectura pública de marcadores AR activos
do $$
begin
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'public' 
      and tablename = 'lugares_marcadores_ar' 
      and policyname = 'lugares_marcadores_lectura_publica'
  ) then
    create policy lugares_marcadores_lectura_publica
      on public.lugares_marcadores_ar for select to anon, authenticated
      using (activo);
  end if;
end $$;

-- 4. Soporte para audios y fotos de marcadores en Storage
-- Asegurar que el bucket permita formatos de audio MP3 / M4A / WAV
update storage.buckets
set allowed_mime_types = array[
  'image/jpeg', 'image/png', 'image/webp',
  'audio/mpeg', 'audio/mp3', 'audio/wav', 'audio/ogg', 'audio/m4a'
]::text[],
file_size_limit = 26214400 -- 25 MB
where id = 'propuestas_lugares';

