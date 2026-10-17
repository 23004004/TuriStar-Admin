-- Prueba reversible de políticas y condiciones de borrado de Catálogo.
do $$
declare
  v_admin uuid;
  v_revisor uuid;
  v_categoria integer;
  v_tipo bigint;
  v_codigo text := 'qa_borrado_' || substr(md5(clock_timestamp()::text), 1, 8);
  v_rows integer;
begin
  select p.id into strict v_admin
    from public.perfiles p join public.roles r on r.id = p.id_rol
    where r.nombre = 'admin';
  select p.id into v_revisor
    from public.perfiles p join public.roles r on r.id = p.id_rol
    where r.nombre = 'revisor_lugares' limit 1;
  if v_revisor is null then
    raise exception 'Falta un perfil revisor para la prueba';
  end if;

  begin
    perform set_config('request.jwt.claim.sub', v_admin::text, true);
    insert into public.categorias (codigo, nombre)
      values (v_codigo, 'Categoría reversible') returning id into v_categoria;
    insert into public.tipos_sitio (codigo, id_categoria, etiqueta)
      values (v_codigo || '.tipo', v_categoria, 'Tipo reversible')
      returning id into v_tipo;

    execute 'set local role authenticated';
    delete from public.categorias where id = v_categoria;
    get diagnostics v_rows = row_count;
    if v_rows <> 0 then raise exception 'Se borró una categoría con tipos'; end if;

    delete from public.tipos_sitio where id = v_tipo;
    get diagnostics v_rows = row_count;
    if v_rows <> 0 then raise exception 'Se borró un tipo activo'; end if;

    update public.tipos_sitio set activo = false where id = v_tipo;
    perform set_config('request.jwt.claim.sub', v_revisor::text, true);
    delete from public.tipos_sitio where id = v_tipo;
    get diagnostics v_rows = row_count;
    if v_rows <> 0 then raise exception 'Un revisor borró un tipo'; end if;

    perform set_config('request.jwt.claim.sub', v_admin::text, true);
    delete from public.tipos_sitio where id = v_tipo;
    get diagnostics v_rows = row_count;
    if v_rows <> 1 then raise exception 'El admin no pudo borrar el tipo libre'; end if;

    delete from public.categorias where id = v_categoria;
    get diagnostics v_rows = row_count;
    if v_rows <> 1 then raise exception 'El admin no pudo borrar la categoría vacía'; end if;

    raise exception 'ROLLBACK_PRUEBA_CATALOGO';
  exception when others then
    execute 'reset role';
    if sqlerrm <> 'ROLLBACK_PRUEBA_CATALOGO' then raise; end if;
  end;
end;
$$;
