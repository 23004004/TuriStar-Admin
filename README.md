# TuriStar Gestión

Segunda aplicación móvil de TuriStar, dedicada a las cuentas de revisión y administración. Es un proyecto Flutter independiente de la app turística y usa el mismo proyecto de Supabase.

## Estado actual

- Acceso con correo y contraseña o con Google.
- Botón de cuenta en el encabezado que muestra el correo de la sesión y el rol actual.
- Entrada al tablero únicamente para cuentas cuyo rol actual en `perfiles` sea `revisor_lugares` o `admin`.
- Inicio compartido y navegación a Solicitudes, Lugares y Más. Usuarios aparece solo para `admin`; Catálogo y Configuración siguen en Más para ambos roles.
- Solicitudes consulta propuestas reales del proyecto Supabase: «No publicadas» muestra las solicitudes sin publicar y «Publicadas» reúne las aprobadas. La lista permite filtrar por estado y responsable, y el detalle muestra imagen privada, ubicación con vista compacta y mapa ampliado interactivo, e historial. Un revisor puede reclamar una propuesta sin responsable. El administrador puede asignarla o reasignarla a un revisor o administrador. Cada cuenta puede tener hasta tres revisiones activas.
- La persona asignada puede solicitar cambios, rechazar o aprobar y publicar desde el detalle. Cambios y rechazo requieren un motivo de al menos 10 caracteres; la publicación pide confirmación. La operación protegida en Supabase comprueba de nuevo la asignación y las reglas de publicación.
- Inicio, Lugares, Usuarios, Catálogo y Configuración siguen siendo prototipos con datos de ejemplo. Los controles de cambio de roles, catálogo, publicación y cobertura solo aparecen al administrador.
- No incluye registro de cuentas. Solicitudes, asignación y decisiones sí escriben en Supabase.

La comprobación de rol en el cliente controla la navegación. La lectura de Solicitudes depende además de las políticas RLS de Supabase y la imagen se descarga con la sesión autenticada. Solo el administrador consulta los perfiles de revisores y administradores para ver nombres y cargas de trabajo. La reclamación, asignación y decisiones usan funciones protegidas en Supabase. La app usa una clave publicable; no incluye una clave secreta ni `service_role`.

Si el autor recibe una solicitud de cambios, el servidor conserva `ultimo_revisor_id` y libera el cupo del revisor. La devolución preferente de la propuesta a esa misma persona después del reenvío queda para una etapa posterior.

Cuando una propuesta se aprueba, el servidor también conserva en `ultimo_revisor_id` quién la aprobó y libera `asignado_a` para no consumir un cupo activo. La pestaña «Publicadas» usa ese identificador para mostrar «Aprobada por» y para filtrar por esa persona; «No publicadas» excluye las aprobadas.

El 8 de octubre de 2026 se probó una reclamación real con una cuenta revisora. El 9 de octubre, «Parque Berlin» se aprobó y publicó desde esa sesión en iOS `Test`. La sección de decisión está justo antes del historial y sus botones centran texto e icono. Device Hub comprobó el recorrido hasta la confirmación, el nuevo estado, el historial y el filtro «Publicada». Supabase confirmó el lugar publicado, la imagen vinculada y su aparición en `lugares_mapa` para `anon`. Cinco pruebas Flutter con repositorio simulado cubren diseño, motivos, confirmación y visibilidad; una prueba SQL reversible cubre las tres decisiones sin conservar datos temporales. La interfaz de la app turística no identifica todavía el lugar por nombre en el mapa.

## Configuración local

1. Copiar `assets/config/secrets.env.example` a `assets/config/secrets.env`.
2. Poner la URL y la clave publicable del mismo proyecto Supabase que usa TuriStar.
3. Ejecutar `flutter pub get` y `flutter run`.

`secrets.env` está excluido de Git. Los identificadores de paquete son propios de esta aplicación: `com.litos.turistarAdmin` en iOS y `com.litos.turistar_admin` en Android.

## Retorno de Google

El OAuth de Google solicita el retorno exacto `turistar-admin://login-callback`. iOS y Android registran ese esquema y host. El 2 de octubre de 2026 se comprobó esa URL en **Authentication > URL Configuration > Redirect URLs** de Supabase Auth, junto a la ruta existente `turistar://login-callback` de la app turística.

La cuenta que complete Google debe tener el rol `revisor_lugares` o `admin` para entrar al tablero. Una cuenta sin ese rol es cerrada en esta aplicación.
