# TuriStar Gestión

Segunda aplicación móvil de TuriStar, dedicada a las cuentas de revisión y administración. Es un proyecto Flutter independiente de la app turística y usa el mismo proyecto de Supabase.

## Estado actual

- Acceso con correo y contraseña o con Google.
- Entrada al tablero únicamente para cuentas cuyo rol actual en `perfiles` sea `revisor_lugares` o `admin`.
- Inicio compartido y navegación a Solicitudes, Lugares y Más. Usuarios aparece solo para `admin`; Catálogo y Configuración siguen en Más para ambos roles.
- Solicitudes consulta propuestas reales del proyecto Supabase en modo de lectura: lista por estado, detalle, imagen privada, ubicación con vista compacta y mapa ampliado interactivo, e historial.
- Inicio, Lugares, Usuarios, Catálogo y Configuración siguen siendo prototipos con datos de ejemplo. Los controles de cambio de roles, catálogo, publicación y cobertura solo aparecen al administrador.
- No incluye registro de cuentas ni decisiones de revisión o cambios administrativos reales.

La comprobación de rol en el cliente controla la navegación. La lectura de Solicitudes depende además de las políticas RLS de Supabase y la imagen se descarga con la sesión autenticada. La consulta no solicita perfiles de otros usuarios. Las futuras operaciones administrativas también deberán depender de RLS y funciones protegidas en Supabase. La app usa una clave publicable; no debe incluir una clave secreta ni `service_role`.

## Configuración local

1. Copiar `assets/config/secrets.env.example` a `assets/config/secrets.env`.
2. Poner la URL y la clave publicable del mismo proyecto Supabase que usa TuriStar.
3. Ejecutar `flutter pub get` y `flutter run`.

`secrets.env` está excluido de Git. Los identificadores de paquete son propios de esta aplicación: `com.litos.turistarAdmin` en iOS y `com.litos.turistar_admin` en Android.

## Retorno de Google

El OAuth de Google solicita el retorno exacto `turistar-admin://login-callback`. iOS y Android registran ese esquema y host. El 2 de octubre de 2026 se comprobó esa URL en **Authentication > URL Configuration > Redirect URLs** de Supabase Auth, junto a la ruta existente `turistar://login-callback` de la app turística.

La cuenta que complete Google debe tener el rol `revisor_lugares` o `admin` para entrar al tablero. Una cuenta sin ese rol es cerrada en esta aplicación.
