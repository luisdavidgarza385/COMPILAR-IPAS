# STATUS — Sensi Reyes

- **Versión:** 1.1.0
- **Entrega:** 2026-12-07 (v1.0.0) / 2026-12-07 (v1.1.0)
- **Estado:** proyecto Theos completo, pendiente de compilar en un equipo con Theos
  y de rellenar offsets de la versión actual de Free Fire.

## Qué incluye

- Menú **oculto**: se abre y se cierra con un toque de **3 dedos** en pantalla
  (sin logo permanente, así no canta en partida).
- Panel compacto con barra lateral de iconos: Misc / ESP / Aim / Tools / Ajustes.
- **Stream mode (hide UI)**: deja de dibujar el ESP (el motor sigue leyendo, el aim no se corta).
- Botón flotante **opcional** (apagado por defecto) como respaldo si el gesto falla.
- ESP: caja, esqueleto, líneas, nombre, distancia, barra de vida, compañeros.
- AIM assist con FOV y suavizado (necesita `rotationOff`).
- Modo DEMO con 3 cajas animadas para validar overlay/menú sin offsets.
- Offsets 100% en `offsets.plist` (sin recompilar al cambiar de versión del juego).
- Soporte rootless y rootful (`ROOTLESS` en el Makefile).
- Ajustes persistentes (NSUserDefaults, suite `com.sensireyes.esp`).

## Pendiente / siguiente paso

1. Compilar con Theos (`make package`) o con el workflow de GitHub Actions → `.deb`.
2. Instalar en dispositivo con jailbreak.
3. Sacar offsets con Il2CppDumper y rellenar `offsets.plist`.
4. Ajustar `matrixTranspose` si las cajas no cuadran.

## Cambios

- 1.1.0 — menú oculto con gesto de 3 dedos (abrir/cerrar), panel compacto con barra de
  iconos, Stream mode (hide UI), tamaño de menú ajustable, botón flotante opcional,
  ajustes persistentes. Se eliminó el logo permanente en pantalla.
- 1.0.0 — versión inicial (menú flotante con logo).
