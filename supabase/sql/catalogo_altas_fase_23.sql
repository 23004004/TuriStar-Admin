-- Permite a administradores autenticados insertar categorías con ID generado.
-- La política RLS categorias_alta_admin sigue controlando las filas nuevas.
grant usage, select on sequence public.categorias_id_seq to authenticated;
