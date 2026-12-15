# GolLine-Godot — Simulador 3D FIFA GLT & Streaming VAR (Godot 4) ⚽

Motor de simulación física 3D de alta precisión (**240 Hz**) y nodo de campo (*Edge*) del ecosistema **GoalLine v2.0**. Desarrollado en **Godot Engine 4.3 (GDScript, Forward Plus)**, simula tandas de penales con efecto Magnus, arquero articulado con IA, sensor geométrico **FIFA Goal-Line Technology (GLT)**, consola de **Replay VAR a 60 FPS** y streaming multicámara 4x en tiempo real hacia el backend en la nube.

---

## Ecosistema GoalLine v2.0

| Repositorio | Rol en la Arquitectura |
| :--- | :--- |
| **`GolLine-Godot`** *(este repo)* | Simulador 3D en Godot 4.3 (`240 Hz`), sensor FIFA GLT, Replay VAR y emisor multicámara 4x. |
| [`GolLine-Back`](https://github.com/GoalLineVer2-PTR/GolLine-Back) | Backend `.NET 8` (Azure Container Apps), API REST, SignalR, WebSocket Relay, MongoDB/Cosmos DB y Cabina VAR Web. |
| [`GolLine-Front`](https://github.com/GoalLineVer2-PTR/GolLine-Front) | Cartel Gigante del Estadio sincronizado en tiempo real (`/ws/var-state` + fallback REST). |

---

## Características Principales

- **Física de precisión a 240 Hz**: integración de gravedad (`9.81 m/s²`), efecto **Magnus** (`MAGNUS_COEFF = 0.08`, spin hasta `±28 rad/s`), arrastre aerodinámico y colisiones exactas con postes, travesaño, red y césped.
- **Sensor Geométrico FIFA GLT**: valida en cada tick el cruce del **100% de la circunferencia del balón** (`ball_pos.z + 0.11 <= 0.0`) entre postes y debajo del travesaño, con visualización 3D de **Cortina Láser GLT**, **Anillo Hawk-Eye** y **Smartwatch del Árbitro**.
- **Arquero Articulado con IA (6 perfiles)**: `Principiante`, `Normal`, `Difícil`, `Modo Dibu Martínez (Élite 95%)`, `Polémica VAR (Atajada en Línea)` y `Sin Arquero`, con 9 colisionadores esféricos acoplados a huesos reales (`BoneAttachment3D`) y animaciones procedurales SLERP.
- **10 Equipos y Parecido Físico (`Character.fbx` + `Skeleton3D`)**: estatura real (`1.70 m`–`1.99 m`), shader de remapeo de piel, peinados/barba procedurales, dorsales 3D y kits personalizables para pateador y arquero.
- **2 Métodos de Disparo + 4 Presets VAR**:
  - **Modo Mouse**: clic izquierdo mantenido sobre el arco para cargar potencia con **Flecha 3D dinámica** + arrastre vertical para efecto comba/carambola.
  - **Modo 2 Barras Gráficas**: selección secuencial de dirección horizontal y altura vertical con `Espacio` (ambos modos permiten tiros fuera del arco).
  - **4 Escenarios calibrados**: *Gol al Ángulo*, *Travesaño/Línea*, *Atajada en Línea* y *Palo y Gol*.
- **7 Cámaras 3D**: Ejecutor, Línea Izquierda, Línea Derecha, Cenital Hawk-Eye, Detrás de la Red, POV del Arquero y Drone 360° interactivo.
- **Replay VAR Local (60 FPS) & Remoto**: grabación automática de frames, scrubbing cuadro a cuadro, cámara lenta (`0.1x`–`1.0x`), salto al punto crítico en vista Hawk-Eye y reproducción de tiros históricos desde MongoDB.
- **Streaming Multicámara 4x (`/ws/godot`)**: captura adaptativa round-robin desde 4 `SubViewport`s (`480×270`, JPEG) + telemetría JSON + recepción de 22 comandos remotos desde la Cabina VAR Web.

---

## Arquitectura y Flujo de Datos

```mermaid
flowchart LR
    subgraph Edge["Estación Local Windows (GPU)"]
        G["GolLine-Godot 4.3\nFísica 240 Hz • 4 SubViewports\nSensor FIFA GLT • IA Arquero"]
    end

    subgraph Cloud["Backend .NET 8 (Local / Azure Container Apps)"]
        API["REST API\n/api/Disparos • /api/EstadoVAR"]
        WS["VarStreamRelayService\n/ws/godot • /ws/var-monitor • /ws/var-state"]
        DB[("MongoDB / Cosmos DB\nColección: disparos")]
    end

    G -- "HTTPS POST/GET (X-Api-Key)" --> API
    G <-- "WSS /ws/godot?apiKey=...\nFrames 4x JPEG + Telemetría / Comandos" --> WS
    API <--> DB
```

---

## Estructura del Proyecto

```text
GolLine-Godot/
├── project.godot              # Configuración del motor (240 Hz, Forward Plus, MSAA 4x, 1600x900)
├── scenes/
│   └── Penal.tscn             # Escena principal única (nodo raíz PenalRoot)
├── scripts/
│   ├── PenalController.gd     # Orquestador: estados, física 240 Hz, cámaras, HUD, Replay y API VAR
│   ├── StadiumBuilder.gd      # Estadio La Bombonera, arco FIFA, láser GLT, Hawk-Eye y flecha 3D
│   ├── GoalkeeperController.gd# IA del arquero (6 niveles), animaciones SLERP y 9 colliders
│   ├── KickerController.gd    # Ejecutor 3D: ReadyStance → RunUp → KickStrike → Reaction
│   ├── HumanModelBuilder.gd   # Carga runtime de Character.fbx, Skeleton3D y shader de piel
│   ├── GoalDetector.gd        # Sensor geométrico FIFA GLT, config de red y cliente HTTP REST
│   ├── VarStreamClient.gd     # Streaming WebSocket 4x (SubViewports JPEG) y comandos remotos
│   ├── RefereeWatchUI.gd      # Smartwatch oficial del árbitro FIFA GLT (HUD procedural)
│   └── TeamCatalog.gd         # Catálogo de 10 equipos con kits y rasgos físicos
└── assets/
    ├── models/player/         # Malla humana Character.fbx y animaciones base
    ├── textures/              # Texturas PBR (césped, indumentaria, piel, guantes, tribunas)
    └── sprites/               # Recursos gráficos auxiliares
```

---

## Requisitos Previos

- **Godot Engine `4.3` o superior** (con soporte para renderer **`Forward Plus` / Vulkan**).
- **Sistema Operativo**: Windows 10/11 con GPU compatible con Vulkan (para renderizado 3D y 4 `SubViewport`s simultáneos).
- **Backend activo** *(opcional para uso offline, requerido para persistencia, Cabina VAR Web y Cartel Estadio)*: instancia local (`http://127.0.0.1:8080`) o desplegada en **Azure Container Apps**.

---

## Instalación y Ejecución

### 1. Clonar el repositorio
```bash
git clone https://github.com/GoalLineVer2-PTR/GolLine-Godot.git
cd GolLine-Godot
```

### 2. Ejecutar el proyecto
- **Desde Godot Editor**: importar `project.godot` y presionar `F5` (escena principal `res://scenes/Penal.tscn`).
- **Desde línea de comandos (Windows PowerShell)**:
  ```powershell
  godot.exe --path "C:\ruta\a\GolLine-Godot"
  ```

---

## Configuración de Red y Variables de Entorno

El módulo `scripts/GoalDetector.gd` resuelve la URL del backend y la API Key siguiendo este orden de prioridad:

1. **Variables de entorno del sistema** *(recomendado)*:
   - `GOALLINE_BACKEND_URL`: URL base `http://` o `https://` del backend (deriva automáticamente `ws://` o `wss://` para `/ws/godot`).
   - `GOALLINE_API_KEY`: clave enviada en el header `X-Api-Key` (HTTP `POST`) y en el parámetro `?apiKey=` (WebSocket `/ws/godot`).
2. **Archivo persistente de usuario**: `user://goalline_config.cfg`:
   ```ini
   [network]
   backend_url="http://127.0.0.1:8080"
   api_key="<TU_API_KEY>"
   ```
3. **Valores por defecto**: configurados en `GoalDetector.gd` apuntando al entorno productivo del proyecto.

Ejemplo de ejecución apuntando a un backend local en PowerShell:
```powershell
$env:GOALLINE_BACKEND_URL = "http://127.0.0.1:8080"
$env:GOALLINE_API_KEY = "<TU_API_KEY>"
godot.exe --path "."
```

> **Nota de seguridad:** No publiques ni compartas claves productivas en repositorios públicos; sobreescribí `GOALLINE_API_KEY` mediante variables de entorno o `user://goalline_config.cfg`.

---

## Controles y Atajos

| Entrada | Acción |
| :--- | :--- |
| **`1` – `7`** | Cambiar entre las 7 cámaras (`[1] Ejecutor`, `[2] Línea Izq`, `[3] Línea Der`, `[4] Hawk-Eye`, `[5] Red`, `[6] POV Arq`, `[7] Drone`). |
| **`Tab`** | Abrir / cerrar el Cajón Lateral de Controles, Sliders, Presets VAR e Historial MongoDB. |
| **`Esc`** | Cancelar carga/oscilador, salir de Replay VAR a modo Vivo o cerrar el Cajón Lateral. |
| **`Espacio`** | En **Modo Vivo**: iniciar/fijar las 2 Barras Gráficas y patear. En **Replay VAR**: pausar/reanudar. |
| **Clic Izq mantenido + Arrastrar Y** *(Modo Mouse)* | Apuntar sobre el arco, cargar potencia oscilante y regular efecto comba (soltar para patear). |
| **Clic Izq + Arrastrar / Rueda** *(Cámara 7 Drone)* | Orbitar libremente alrededor del arco y hacer zoom (`2 m` a `22 m`). |

---

## Integración con Backend y Protocolo VAR

- **HTTP REST**:
  - `POST /api/EstadoVAR`: notifica `idle`, `gol` o `nogol` en tiempo real.
  - `POST /api/Disparos`: persiste coordenadas, velocidad, efecto, potencia, acción del arquero, porcentaje de cruce y el arreglo `framesReplay[]`.
  - `GET /api/Disparos`: carga el historial de disparos y mide latencia en ms.
- **WebSocket `/ws/godot`**:
  - **Video binario**: paquetes `[1 byte slot_idx (0..3)] + [JPEG 480×270 calidad 0.68]` (~14 FPS/cámara en actividad, ~2.5 FPS en reposo).
  - **Telemetría JSON**: emitida cada `50 ms` en actividad (`250 ms` en reposo) con estado de balón, arquero, marcador, overlays y replay.
  - **Comandos remotos**: soporta control de cámaras (`switch_line_cam`, `switch_net_cam`, `set_main_cam`, `drone_orbit`), replay (`replay_play/pause/toggle/seek/step/critical/speed/exit`, `load_history_shot`), overlays (`toggle_laser`, `toggle_hawkeye`) y presets (`run_preset`).

---

## Parámetros Técnicos de Referencia

| Parámetro | Valor |
| :--- | :--- |
| **Tick de Física** | `240 Hz` (`max_physics_steps_per_frame = 8`) |
| **Dimensiones del Arco (FIFA)** | `7.32 m` ancho × `2.44 m` alto × `1.90 m` profundidad (`POST_RADIUS = 0.06 m`) |
| **Balón & Punto Penal** | `BALL_RADIUS = 0.11 m`, `PENALTY_SPOT_Z = 11.0 m`, `GOAL_LINE_Z = 0.0 m` |
| **Rango de Velocidad de Tiro** | `17.55 m/s` (~63 km/h) a `36.0 m/s` (~129.6 km/h) |
| **Renderizado** | `Forward Plus`, `MSAA 4x`, sombras `4096×4096`, `TONE_MAPPER_ACES` |
