# TuriStar Gestión

Segunda aplicación móvil de TuriStar, dedicada a las cuentas de revisión y administración. Es un proyecto Flutter independiente de la app turística y usa el mismo proyecto de Supabase.

## Estado actual

- Acceso con correo y contraseña o con Google.
- Pantalla «Mi perfil» accesible desde el botón de cuenta del encabezado y desde Inicio. Consulta nombre, correo, rol, estado y número de propuestas en curso asignadas a la cuenta actual; muestra los cupos disponibles, permite recargar y cerrar sesión.
- Entrada al tablero únicamente para cuentas cuyo rol actual en `perfiles` sea `revisor_lugares` o `admin`.
- Inicio compartido con recuentos reales de solicitudes pendientes, en revisión, esperando correcciones y lugares publicados. Las tarjetas de propuestas y las cinco propuestas actualizadas más recientemente abren Solicitudes con el estado correspondiente. Usuarios aparece solo para `admin`; Catálogo y Configuración están en Más para ambos roles.
- Solicitudes consulta propuestas reales del proyecto Supabase. La pantalla tiene tarjetas desplegables para Mis revisiones, Sin responsable, Todo en curso, Equipo (solo administrador), Rechazadas y Publicadas; solo una se abre a la vez. Equipo permite buscar y elegir una persona. Los accesos desde Inicio conservan el estado de la propuesta al abrir Todo en curso. El detalle muestra imagen privada, ubicación con vista compacta y mapa ampliado interactivo, e historial. Un revisor puede reclamar una propuesta sin responsable. El administrador puede asignar, reasignar o desasignar una revisión en curso. Cada cuenta puede tener hasta tres revisiones en curso asignadas.
- La pantalla Solicitudes abre con una indicación breve para elegir una tarjeta. El límite de tres se explica dentro de Mis revisiones. En el simulador iOS `Test` se reinstaló esta versión después de comprobar que seguía visible una instalación anterior con filtros y un párrafo extenso.
- La persona asignada puede solicitar cambios, rechazar o aprobar y publicar desde el detalle. Cambios y rechazo requieren un motivo de al menos 10 caracteres; la publicación pide confirmación. La operación protegida en Supabase comprueba de nuevo la asignación y las reglas de publicación.
- Usuarios pagina perfiles de 20 en 20 desde Supabase, busca por nombre y filtra por rol. El administrador puede editar el nombre, cambiar el rol y desactivar o reactivar otra cuenta. La desactivación conserva el perfil y el historial; exige reasignar antes las revisiones en curso. La app no permite administrar la propia cuenta desde esta pantalla.
- Lugares consulta el catálogo real con búsqueda por nombre y páginas de 20. El administrador puede filtrar por publicación, consultar el detalle e historial y publicar o despublicar con un motivo registrado. El revisor solo consulta lugares publicados.
- Catálogo presenta una tarjeta por categoría y, dentro de ella, seis tipos por página con búsqueda propia. El administrador puede crear categorías y tipos, editar sus etiquetas, descripciones y estados, y consultar cuántos lugares turísticos y propuestas los usan. Supabase genera el código estable a partir del nombre o la etiqueta y asigna el siguiente orden dentro de la categoría al crear un tipo; el formulario no pide esos datos. Un tipo solo puede borrarse inactivo y sin usos; una categoría solo puede borrarse sin tipos, lugares, propuestas, propiedades vinculadas ni sugerencias. Supabase comprueba estas condiciones al borrar. La categoría histórica de prueba se presenta sin edición ni borrado. El revisor solo consulta registros activos. Propiedades y Alias quedan fuera de esta pantalla mientras se define el uso de propiedades dinámicas en la app turística.
- Los modales de Gestión comparten el componente visual `lib/widgets/app_dialog.dart`, con encabezado, tipografía y espaciado comunes. El tema usa blanco y gris claro como base, azul marino para texto y azul para acciones; amarillo y naranja quedan para acentos.

Catálogo mantiene una sola categoría abierta. «Nueva categoría» está junto al título y «Nuevo tipo» y «Editar categoría» aparecen juntos dentro de la tarjeta. Los códigos internos no se muestran en las tarjetas ni en los formularios. Las descripciones de categorías y tipos tienen límite de 500 caracteres en la interfaz, el repositorio y Supabase (fase 26).

Nombre de categoría es obligatorio (2 a 120 caracteres), Etiqueta de tipo es obligatoria (2 a 100) y Descripción es opcional. Los formularios indican esta regla y permanecen abiertos cuando se intenta guardar un nombre vacío o compuesto solo de espacios. La fase 27 de Supabase añadió la restricción de longitud del nombre de categoría; la etiqueta de tipo ya tenía una equivalente.
- Configuración sigue siendo un prototipo con datos de ejemplo.
- No incluye registro de cuentas. Solicitudes, asignación, decisiones, gestión de usuarios, cambios de publicación en Lugares y ediciones de Catálogo escriben en Supabase.

La comprobación de rol en el cliente controla la navegación. La lectura de Solicitudes depende además de las políticas RLS de Supabase y la imagen se descarga con la sesión autenticada. Revisores y administradores consultan nombres de personal mediante una función restringida; solo el administrador puede asignar a terceros o desasignar revisiones en curso. La reclamación, asignación y decisiones usan funciones protegidas en Supabase. La app usa una clave publicable; no incluye una clave secreta ni `service_role`.

Para nuevas decisiones, solicitar cambios conserva a la persona asignada y ocupa uno de sus tres cupos. Cuando el autor reenvía, el historial muestra «Cambios realizados por el solicitante» y luego «En revisión» con esa misma persona responsable. Las propuestas antiguas que ya esperaban cambios sin asignación conservan su estado previo y pueden usar el retorno preferente al reenviarse.

Para nuevas decisiones, rechazo y aprobación conservan `asignado_a` y muestran quién decidió. El historial identifica a quien rechazó a partir del actor registrado. Una propuesta rechazada o publicada no puede desasignarse y no ocupa uno de los tres cupos. Las propuestas anteriores permanecen como estaban. «Publicadas» muestra al aprobador; «En curso» excluye las aprobadas y las rechazadas. La fase 28 de Supabase aplica el límite y el bloqueo de desasignación en el servidor; la fase 29 usa el mismo límite al devolver una propuesta corregida a su revisor anterior.

El 8 de octubre de 2026 se probó una reclamación real con una cuenta revisora. El 9 de octubre, «Parque Berlin» se aprobó y publicó desde esa sesión en iOS `Test`. La sección de decisión está justo antes del historial y sus botones centran texto e icono. Device Hub comprobó el recorrido hasta la confirmación, el nuevo estado, el historial y el filtro «Publicada». Supabase confirmó el lugar publicado, la imagen vinculada y su aparición en `lugares_mapa` para `anon`. Cinco pruebas Flutter con repositorio simulado cubren diseño, motivos, confirmación y visibilidad; una prueba SQL reversible cubre las tres decisiones sin conservar datos temporales. La interfaz de la app turística no identifica todavía el lugar por nombre en el mapa.

## Configuración local

1. Copiar `assets/config/secrets.env.example` a `assets/config/secrets.env`.
2. Poner la URL y la clave publicable del mismo proyecto Supabase que usa TuriStar.
3. Ejecutar `flutter pub get` y `flutter run`.

`secrets.env` está excluido de Git. Los identificadores de paquete son propios de esta aplicación: `com.litos.turistarAdmin` en iOS y `com.litos.turistar_admin` en Android.

## Retorno de Google

El OAuth de Google solicita el retorno exacto `turistar-admin://login-callback`. iOS y Android registran ese esquema y host. El 2 de octubre de 2026 se comprobó esa URL en **Authentication > URL Configuration > Redirect URLs** de Supabase Auth, junto a la ruta existente `turistar://login-callback` de la app turística.

La cuenta que complete Google debe tener el rol `revisor_lugares` o `admin` para entrar al tablero. Una cuenta sin ese rol es cerrada en esta aplicación.

La edición del nombre y la activación se hacen mediante la función protegida `admin-usuarios`; el cliente móvil no contiene la clave de servicio. El bloqueo de Auth evita nuevos accesos y renovaciones de sesión, pero un token de acceso ya emitido puede seguir válido hasta su vencimiento. La app de Gestión también comprueba `desactivado_en` al abrir el tablero.

## Propiedades del catálogo

La interfaz de propiedades queda pendiente de definir junto con su consumo dinámico en la app turística. El código y las fases de base de datos de esta función se conservan, pero no se ofrecen altas ni ediciones desde Catálogo. Una propiedad nueva comienza inactiva y requiere al menos una categoría turística activa. Los códigos usan el formato `grupo.nombre`; las opciones se escriben una por línea como `codigo|Etiqueta visible`.

Los archivos de `supabase/sql/` son copias de las fases remotas 20 a 27. El RPC `guardar_atributo_catalogo` guarda definición y categorías en una sola transacción, usa `SECURITY INVOKER` y comprueba el rol administrativo. La fase 22 protege relaciones con categorías que ya tienen valores. La fase 23 permite usar la secuencia de categorías al rol autenticado; la política RLS mantiene la escritura exclusiva del administrador. La fase 24 añade políticas de borrado y lectura administrativa de usos. La fase 25 genera códigos y orden al insertar, serializa altas simultáneas dentro de cada categoría y deja los códigos inmutables al editar. `supabase/tests/catalogo_claves_orden_rollback.sql` comprueba estas reglas en una transacción reversible. La prueba completa de borrado permitido en `supabase/tests/catalogo_borrado_rollback.sql` continúa pendiente por el error previo del conector.
