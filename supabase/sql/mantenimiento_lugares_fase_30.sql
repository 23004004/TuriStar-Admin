-- Fase 30: Mantenimiento de Lugares Turísticos por Administradores
-- Habilita permisos y políticas RLS para que administradores puedan:
-- 1. Actualizar registros en 'lugares_turisticos' (categoría, departamento, validaciones, etc.).
-- 2. Gestionar registros en 'lugares_imagenes' (vincular o desvincular imágenes).
-- 3. Subir, modificar y eliminar archivos en el bucket de storage 'propuestas_lugares'.

-- Permisos sobre tablas
grant update on public.lugares_turisticos to authenticated;
grant select, insert, update, delete on public.lugares_imagenes to authenticated;

-- 1. Política de actualización en lugares_turisticos para administradores
do $$
begin
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'public' 
      and tablename = 'lugares_turisticos' 
      and policyname = 'lugares_turisticos_edicion_admin'
  ) then
    create policy lugares_turisticos_edicion_admin
      on public.lugares_turisticos for update to authenticated
      using ((select app_private.is_admin()))
      with check ((select app_private.is_admin()));
  end if;
end $$;

-- 2. Política de gestión en lugares_imagenes para administradores
do $$
begin
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'public' 
      and tablename = 'lugares_imagenes' 
      and policyname = 'lugares_imagenes_gestion_admin'
  ) then
    create policy lugares_imagenes_gestion_admin
      on public.lugares_imagenes for all to authenticated
      using ((select app_private.is_admin()))
      with check ((select app_private.is_admin()));
  end if;
end $$;

-- 3. Políticas en storage.objects para el bucket 'propuestas_lugares'
do $$
begin
  -- Inserción / subida de imágenes
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'storage' 
      and tablename = 'objects' 
      and policyname = 'propuestas_lugares_admin_insert'
  ) then
    create policy propuestas_lugares_admin_insert
      on storage.objects for insert to authenticated
      with check (
        bucket_id = 'propuestas_lugares'
        and (
          (select app_private.is_admin())
          or (storage.foldername(name))[1] = (auth.uid())::text
        )
      );
  end if;

  -- Actualización / sobrescritura de imágenes
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'storage' 
      and tablename = 'objects' 
      and policyname = 'propuestas_lugares_admin_update'
  ) then
    create policy propuestas_lugares_admin_update
      on storage.objects for update to authenticated
      using (
        bucket_id = 'propuestas_lugares'
        and (
          (select app_private.is_admin())
          or (storage.foldername(name))[1] = (auth.uid())::text
        )
      );
  end if;

  -- Eliminación de imágenes
  if not exists (
    select 1 from pg_policies 
    where schemaname = 'storage' 
      and tablename = 'objects' 
      and policyname = 'propuestas_lugares_admin_delete'
  ) then
    create policy propuestas_lugares_admin_delete
      on storage.objects for delete to authenticated
      using (
        bucket_id = 'propuestas_lugares'
        and (
          (select app_private.is_admin())
          or (storage.foldername(name))[1] = (auth.uid())::text
        )
      );
  end if;
end $$;
