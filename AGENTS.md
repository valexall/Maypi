# Maypi

## Contexto

Maypi es el nombre del proyecto Flutter y de la aplicación prototipo. Explora el rastreo de camiones recolectores de residuos sólidos en Abancay, Perú. El prototipo es independiente; no debe presentarse como una aplicación oficial de la Municipalidad Provincial de Abancay sin autorización.

## Objetivo del MVP

La vista ciudadana mostrará un mapa interactivo, la ubicación del camión, su recorrido desde el inicio del viaje, la ubicación del ciudadano y el estado de actualización. El modo operador permitirá iniciar y finalizar un recorrido, obtener coordenadas GPS y transmitirlas automáticamente, incluso con la pantalla apagada.

## Stack acordado

- Flutter y Dart; primera plataforma Android.
- Supabase Auth, PostgreSQL y Realtime para identidad y transmisión de posiciones.
- OpenStreetMap con `flutter_map` y `latlong2`.
- `geolocator` para ubicación y seguimiento GPS.
- Material Design 3.
- Poppins como tipografía global. Para un uso sin conexión, empaquetar los archivos de fuente en assets antes de una versión de distribución.

## Identidad visual

- Morado institucional: `#90529B`.
- Morado oscuro: `#491263`.
- Amarillo de énfasis: `#FFCA28`.
- Texto principal: `#061039`.
- Superficie: `#F7F7FA`.
- Verde GPS y estado activo: `#248653`.
- Azul para ubicación ciudadana; rojo para errores.
- Usar superficies claras, espacio visual, esquinas redondeadas y sombras sutiles. Mantener la jerarquía y accesibilidad desde el tema global de `ThemeData` y `ColorScheme`; evitar estilos repetidos por pantalla.
- No distorsionar el logotipo municipal. No incluirlo como aval institucional; usarlo solo con autorización y conservar sus proporciones originales.

## Estructura y límites

Mantener una separación sencilla entre `models`, `services`, `features/.../presentation` y componentes reutilizables cuando aparezcan. Evitar dependencias y capas que no se necesiten todavía. Los datos de muestra deben identificarse como tales y nunca presentarse como posiciones GPS reales.

Quedan fuera del MVP inicial: horarios, rutas municipales predefinidas, notificaciones de proximidad, inteligencia artificial y paneles administrativos.

## Plan incremental y criterios de avance

1. **Base y mapa:** proyecto Flutter, estructura inicial, tema visual y mapa OSM centrado en Abancay, con marcadores y trayectoria de muestra. Avanzar únicamente cuando `flutter pub get`, `flutter analyze` y una ejecución en Android confirmen que carga el mapa y sus controles.
2. **Datos y Supabase:** definir modelos de recorrido y posición; configurar Supabase Auth, PostgreSQL y Realtime con políticas de desarrollo revisables. Validar lectura y escritura antes de conectar GPS.
3. **Modo ciudadano:** leer la posición del camión y la trayectoria en tiempo real, solicitar ubicación del ciudadano y mostrar el estado/antigüedad de los datos.
4. **Modo operador:** iniciar/finalizar recorridos y transmitir posiciones GPS. Validar permisos, funcionamiento en segundo plano y recuperación ante pérdida de conectividad en Android.
5. **Cierre del MVP:** revisar flujos completos ciudadano-operador y preparar configuración de compilación Android.

Cada fase debe tener una comprobación observable antes de comenzar la siguiente. No anticipar funcionalidades excluidas ni reemplazar datos de muestra por datos reales sin la integración correspondiente.
