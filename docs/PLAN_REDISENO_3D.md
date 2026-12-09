# Plan: rediseño a motocross 3D

Objetivo: motocross 3D estilizado y colorido, con físicas realistas y multijugador para 4 jugadores, sin perder lo que ya funciona (modo inglés, progresión, garaje, tutorial).

## Punto de partida

| Sistema | Hoy | Qué pasa con él |
|---|---|---|
| Físicas | 2D: `VehiclePhysics`, `Wheel`, `Suspension`, `Chassis`, `VerletRig` | Se reescriben en 3D (fase 1) |
| Vista | `World3DView` dibuja en 3D la simulación 2D | Pasa a ser el mundo real con colisiones (fase 2) |
| Pistas | 10 pistas `.tres` con perfil lineal (`TrackProfile`) | Se añaden circuitos cerrados 3D (fase 2) |
| Red | `NetworkManager`, `NetSnapshot`, `NetInterpolator`, `RemoteBike`, lobby | Se reutiliza la base y cambia el estado a 3D (fase 4) |
| Interfaz | `RaceHUD` y `UITheme` en naranja | Nuevo tema morado, negro y blanco (fase 5) |
| Inglés | Letras en la pista, `WordHUD`, tutorial | Se mantiene y se coloca en el circuito 3D |

La versión 2D se conserva hasta que la 3D la iguale. Cada fase termina jugable y con pruebas.

## Fase 1 — Moto con física 3D (prioridad máxima)
- `scripts/vehicles3d/`: `Bike3D` (RigidBody3D) con dos ruedas por raycast: suspensión resorte-amortiguador, tracción por rueda y curva de agarre lateral para derrapes controlables.
- Motor con marchas y curva de par (aceleración progresiva). Freno delantero y trasero separados.
- Dirección que depende de la velocidad. Inclinación en curva calculada (contra-manillar simplificado). Centro de gravedad bajo y ajustable.
- Piloto que reparte el peso (Q/E adelante y atrás) y cambia el cabeceo en el aire.
- Aterrizajes con absorción de impactos, y caída si el impacto o el ángulo se pasan del límite (reutiliza la lógica de `CrashDetector`).
- Ajustes en un `Resource` (`BikeTuning3D`) por moto, ligado a `VehicleStats` y a las mejoras.
- Pruebas automáticas: aceleración de 0 a 60, distancia de frenado, salto de una rampa conocida, estabilidad en pendiente.

## Fase 2 — Circuito compacto de motocross
- Circuito cerrado con curvas trazado con `Path3D`. La pista se genera por extrusión con colisión `ConcavePolygonShape3D`.
- Desniveles, rampas de salto, lomas pequeñas (whoops), peraltes y charcos de lodo.
- Alrededor: lo que ya hay en `World3DView` (árboles, pasto, rocas, cercas, banderas, torre y montañas), instanciado con MultiMesh y colocado siguiendo el trazado.
- Checkpoints y meta como `Area3D`, con vueltas y posición en carrera.

## Fase 3 — Cámara y controles
- Cámara en tercera persona con muelle (`SpringArm3D`): retraso suave, se aleja en los saltos y no atraviesa el terreno.
- Órbita con el ratón o el stick derecho, y recentrado automático.
- Controles: W/S acelerar y frenar, A/D dirección, Q/E peso del piloto, Espacio freno trasero, Shift/Ctrl cambio de marcha manual (opcional). También mando y táctil.

## Fase 4 — Multijugador (4 jugadores)
- Reutiliza `NetworkManager`, el lobby y `NetClock`.
- El estado de la moto pasa a ser 3D: posición, rotación, velocidad, compresión de la suspensión, marcha y estado (corriendo, caído o en meta).
- Interpolación con búfer de ~100 ms y extrapolación corta.
- Nombres de usuario sobre cada moto, posición en carrera calculada por el servidor y prueba de conexión con 4 clientes locales.

## Fase 5 — Interfaz morado, negro y blanco
- Velocímetro, marcha actual, minimapa (vista superior del `Path3D`), lista de jugadores con posición, temporizador y vueltas.
- `UITheme` con la nueva paleta, aplicado también a los menús.

## Fase 6 — Rendimiento y cierre
- Rangos de visibilidad y LOD en árboles y pasto, distancia de sombras ajustada y colisiones simples (cajas y cápsulas) en el decorado.
- Medición de FPS en PC y móvil, limpieza del código 2D que ya no se use y suite de pruebas completa.

## Riesgos
- La física 3D realista necesita varias rondas de ajuste: cada ronda se prueba jugando.
- Las 10 pistas 2D no pasan solas a circuitos cerrados. Se empieza con 1 circuito nuevo y se decide después si se convierten las demás.
- El tamaño de las fases 1 y 2 es grande: cada una se entrega por separado.

## Pendiente del usuario
- Enviar la imagen de referencia: no llegó adjunta.
