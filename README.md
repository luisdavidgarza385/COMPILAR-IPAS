# SENSI REYES — ESP / AIM para Free Fire (iOS)

Proyecto **Theos listo para compilar**. Al compilar sale un `.deb` que inyecta el dylib
en Free Fire y muestra un menú **oculto**: se abre y se cierra con un toque de **3 dedos**.

```
3 dedos  ->  abre / cierra el panel (compacto, con barra de iconos)
             ESP caja / esqueleto / líneas / nombre / distancia / vida / compañeros
             AIM assist con FOV y suavizado
             Stream mode (hide UI) -> oculta el ESP para stream
             Modo DEMO para probar el overlay sin offsets
```

---

## 1. Qué hay que tener

| Cosa | Detalle |
|---|---|
| iPhone | **con jailbreak** (Dopamine / unc0ver / palera1n). Sin jailbreak no hay forma real de leer la memoria de otra app |
| iOS | 14.0 – 16.x (el proyecto compila para 14.0+) |
| Equipo | Mac o Linux/WSL con **Theos** instalado |
| Juego | Free Fire (`com.dts.freefireth`) o Free Fire MAX (`com.dts.freefiremax`) |

> Importante: **iOS no acepta "externals"**, no existe un programa aparte que lea la memoria
> del juego desde fuera (iOS no deja abrir procesos ajenos). Lo que sí funciona, y es lo que
> hace este proyecto, es el método que usan todos los menús de iOS: dylib inyectado dentro
> del juego + ventana overlay encima. El "menú externo con logo" que pediste es exactamente esto.

---

## 2. Compilar

```bash
# 1) Theos
export THEOS=~/theos

# 2) ir al proyecto
cd SensiReyes

# 3) compilar
make clean package
```

Te deja el paquete en:

```
packages/com.sensireyes.esp_1.1.0_iphoneos-arm64.deb
```

Configuración en el `Makefile`:

* `ROOTLESS = 1` → Dopamine / palera1n rootless / Xina
* `ROOTLESS = 0` → unc0ver / checkra1n rootful

Si compilas en Linux/WSL, el `TARGET` ya está puesto en `iphone:clang:latest:14.0`
(usa el SDK de iOS que tenga tu Theos).

---

## 3. Instalar

**Opción A — desde el propio Mac con el iPhone conectado:**

```bash
make install
```

**Opción B — a mano:** copia el `.deb` al iPhone (AirDrop / Filza / `scp`), y:

```bash
dpkg -i com.sensireyes.esp_1.1.0_iphoneos-arm64.deb   # o ábrelo con Sileo/Zebra
killall -9 FreeFire
```

**Opción C — Sileo:** añade el `.deb` a un repo local y instálalo desde ahí.

---

## 4. Usar

1. Abre Free Fire.
2. A los 2–3 segundos ya está cargado, pero **no verás nada en pantalla** (así no canta).
3. **Toca con 3 dedos en cualquier parte de la pantalla** → se abre el panel centrado.
4. **Otros 3 dedos** (en cualquier parte, o sobre el panel) → se cierra.
5. El panel se mueve arrastrando desde el título, y el tamaño se cambia en **Ajustes → Tamaño del menú**.
6. Pestañas de la barra izquierda:

| Icono | Pestaña | Qué hay |
|---|---|---|
| ojo | **Misc** | Stream mode (hide UI), vibración, botón flotante de emergencia, cerrar menú |
| mira | **ESP** | Caja, Esqueleto, Líneas, Nombre, Distancia, Barra de vida, Compañeros |
| diana | **Aim** | Aim assist on/off, FOV, Suavizado |
| llave | **Tools** | Recargar offsets, Modo DEMO, Centrar menú |
| engranaje | **Ajustes** | Tamaño del menú, Restablecer ajustes |

**Stream mode (hide UI)** → deja de dibujar el ESP y el botón flotante (el motor sigue
leyendo memoria, así que el aim assist no se corta). El menú se abre igual con 3 dedos
y se cierra solo al activarlo.

Si el gesto de 3 dedos no responde en tu dispositivo, activa **Misc → Botón flotante**:
aparece el logo en el borde y con tocarlo se abre el panel. Viene **desactivado** por defecto
para que no se vea nada en pantalla.

La primera vez que lo abras verás el aviso **MODO DEMO**: son 3 cajas de prueba
que se mueven. Eso confirma que el overlay y el menú funcionan. Para ver jugadores
reales hay que rellenar los offsets (punto 5).

---

## 5. Offsets (la única parte que depende de la versión del juego)

Los offsets cambian con cada actualización de Free Fire. Están todos en:

```
/Library/Application Support/SensiReyes/offsets.plist
```

(rootless: `/var/jb/Library/Application Support/SensiReyes/offsets.plist`)

Editable con Filza o desde el PC. Con **todo a 0** el menú arranca en modo DEMO.

### Cómo sacarlos

1. Saca del IPA de Free Fire:
   * el binario `UnityFramework` (en `Frameworks/UnityFramework.framework/`)
   * `Data/Managed/Metadata/global-metadata.dat`
2. Pásalos por **Il2CppDumper** (`Il2CppDumper UnityFramework global-metadata.dat`).
   Te genera `dump.cs`, `script.json` y `il2cpp.h`.
3. Busca las clases típicas: `Player`, `LocalPlayer`, `GameManager`, `Camera`,
   `Match`, `PlayerList`. En `dump.cs` cada campo viene con su offset, por ejemplo:
   `public Vector3 m_Position; // 0x38`
4. Rellena el plist:

| Clave | Qué es |
|---|---|
| `imageName` | nombre de la imagen donde están las clases (`UnityFramework`) |
| `matchChain` | cadena de punteros desde la base de la imagen hasta el objeto de partida. Ej: `["0x9A1B2C0", "0x50", "0x18"]` |
| `localPlayerOff` | offset dentro de la partida hasta tu jugador |
| `entityListOff` | offset hasta la lista de jugadores |
| `entityCountOff` | solo si tu lista no es `List<T>` (array plano + contador aparte) |
| `matrixOff` | matriz view-projection de la cámara (16 floats) |
| `cameraOff` | posición de cámara (si no usas la de tu jugador) |
| `entityStride` | tamaño de cada elemento del array (`0x8` = array de punteros) |
| `posOff` | posición del jugador (Vector3) |
| `headOff` | posición de la cabeza (opcional, si no hay se estima) |
| `healthOff` / `maxHealthOff` | vida |
| `nameOff` | puntero al `System.String` del nombre |
| `teamOff` | equipo |
| `deadOff` | flag de muerto |
| `knockedOff` | flag de derribado |
| `rotationOff` | rotación de tu jugador (solo para AIM) |
| `matrixTranspose` | si las cajas salen descolocadas, pon `true` |

5. Pulsa **Recargar offsets** dentro del menú.

Si las cajas salen descolocadas, casi siempre es la matriz transpuesta o el
`stride`: revisa `matrixOff` y `entityStride` primero, y prueba
`matrixTranspose` en `true` / `false`.

---

## 6. Estructura del proyecto

```
SensiReyes/
├── Makefile                  # compilación + ROOTLESS
├── control                   # metadatos del .deb
├── SensiReyes.plist          # filtro: en qué apps se inyecta
├── Sources/
│   ├── Tweak.xm              # arranque del dylib
│   ├── SRMemory.h/.m         # lectura/escritura de memoria, strings Unity
│   ├── SRConfig.h/.m         # offsets + ajustes guardados
│   ├── SREngine.h/.m         # world-to-screen, jugadores, AIM
│   ├── SROverlay.h/.m        # ventana transparente + dibujo del ESP
│   └── SRMenu.h/.m           # panel con gesto de 3 dedos + stream mode
├── Resources/                # logo (512, @2x, @3x) + icono
└── layout/                   # lo que se instala en el dispositivo
    ├── Library/Application Support/SensiReyes/
    │   ├── offsets.plist
    │   └── Resources/logo.png
    └── usr/lib/SensiReyes/logo.png
```

---

## 7. Notas

* Usa **cuenta secundaria**. Cualquier cosa que toque la memoria del juego puede
  acabar en ban.
* El ESP solo dibuja dentro de la partida: en el lobby no hay jugadores que leer.
* El AIM está limitado por `rotationOff`; si ese offset está a 0 el interruptor no
  hace nada (no rompe nada).
* Si el logo no aparece, comprueba que el `.deb` instaló
  `Library/Application Support/SensiReyes/Resources/logo.png`.

---

## 8. Compilar en GitHub (sin Mac, sin Theos en tu PC)

El repo ya trae el workflow listo en `.github/workflows/build.yml`. Pasos:

1. Crea un repo **privado** en GitHub y sube la carpeta entera
   (que incluya la carpeta oculta `.github/`).

   ```bash
   cd SensiReyes
   git init
   git add .
   git commit -m "SensiReyes iOS"
   git branch -M main
   git remote add origin https://github.com/TU_USUARIO/SensiReyes.git
   git push -u origin main
   ```

2. Ve a la pestaña **Actions** → *Build SensiReyes (.deb)* → **Run workflow**
   (también se lanza solo al hacer push).

3. Cuando termine (unos 3-5 min), entra en la ejecución → abajo en
   **Artifacts** → descarga `SensiReyes-deb`. Dentro está el `.deb`.

4. Pasa el `.deb` al iPhone (AirDrop, Filza, `scp`) y ábrelo con **Sileo** o
   **Filza** → instalar. Luego `respring`.

### Atajo: que quede como Release
Sube un tag y el `.deb` se publica en Releases (descarga directa, sin login):

```bash
git tag v1.1.0
git push origin v1.0.0
```

### Opciones del build
* Rootless (Dopamine / palera1n rootless) → en `Makefile`: `export ROOTLESS = 1` (por defecto)
* Rootful (unc0ver / checkra1n / palera1n rootful) → `export ROOTLESS = 0`

### Si el linker se queja de `substrate`
En `Makefile` cambia:

```make
SensiReyes_LIBRARIES = substrate
```
por:
```make
SensiReyes_LDFLAGS = -undefined dynamic_lookup
```

El dylib resuelve `MSHookFunction` en runtime igual, no hace falta linkear.

### Coste
* Repo **público** → los minutos de macOS runner son gratis.
* Repo **privado** → gasta minutos (macOS cuenta x10, unos 4-6 min por build).
