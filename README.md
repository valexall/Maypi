# Maypi

Prototipo independiente de seguimiento ciudadano en Abancay. `flutter run` abre la vista ciudadana con el mapa de OpenStreetMap y permite mostrar la ubicación del teléfono. El seguimiento del camión y el acceso de conductor requieren configurar Supabase.

## Configurar Supabase para la prueba

1. Crear un proyecto de desarrollo exclusivo de Maypi. Habilitar la Data API y mantener el esquema `public` entre los expuestos. En el SQL Editor, ejecutar una sola vez la [migración de seguimiento](supabase/migrations/20261201000000_maypi_tracking.sql). La migración configura los permisos y habilita Realtime para el estado del recorrido.
2. En Authentication, habilitar el inicio anónimo y el acceso con correo electrónico y contraseña. El modo ciudadano inicia sesión automáticamente.
3. Crear el usuario de operador en Authentication, confirmar su correo para la prueba y copiar su UUID. En el SQL Editor, sustituir el marcador de posición por ese UUID y ejecutar:

   ```sql
   insert into maypi_private.operators (user_id)
   values ('<UUID-del-operador>');
   ```

4. Obtener la URL del proyecto y la clave publicable desde Connect en el panel de Supabase. Crear `maypi.dev.local.json` en el directorio del proyecto. El archivo se ignora en git. El operador ingresa su contraseña en el teléfono.

   ```json
   {
     "MAYPI_SUPABASE_URL": "https://<project-ref>.supabase.co",
     "MAYPI_SUPABASE_PUBLISHABLE_KEY": "sb_publishable_..."
   }
   ```

## Probar en dos Android

En Android Studio, ejecuta la configuración `main.dart` con estos **Additional run args** para habilitar el ingreso de conductor desde el menú de Inicio.

```text
--dart-define-from-file=maypi.dev.local.json --dart-define=MAYPI_MODE=citizen
```

Ejecutar `flutter devices` y elegir el ID de cada teléfono. Instalar la misma compilación conectada a Supabase en ambos.

```powershell
flutter run -d <android-emisor> --dart-define-from-file=maypi.dev.local.json --dart-define=MAYPI_MODE=citizen
flutter run -d <android-receptor> --dart-define-from-file=maypi.dev.local.json --dart-define=MAYPI_MODE=citizen
```

1. Al abrir Maypi en el receptor, conceder el permiso de ubicación para mostrar «Mi ubicación». Se admite ubicación aproximada. Completar la bienvenida una vez y abrir «En vivo».
2. En el emisor, abrir el menú junto a la campana en Inicio y elegir «Modo conductor». Ingresar con la cuenta habilitada y conceder ubicación precisa. Comprobar que el emisor muestra su propia posición y que el receptor todavía muestra «Sin recorrido activo». Tocar «Iniciar recorrido», conceder notificaciones si Android las solicita y esperar una posición nueva. El marcador aparece en el receptor cuando Supabase confirma el inicio.
3. Caminar con el emisor y comprobar que el receptor actualiza el marcador y la trayectoria. Bloquear la pantalla del emisor y comprobar que llegan más posiciones.
4. Cortar y restablecer internet en el emisor. Verificar que se envían los puntos pendientes en orden. Al finalizar, el ciudadano debe ver «Sin recorrido activo». Si se finaliza sin internet, la captura se detiene y el cierre se confirma al reconectar. «Cerrar recorrido anterior» permite limpiar un viaje del mismo operador si Android detuvo el proceso.

La posición que ve el conductor antes de iniciar se usa para su mapa local. Maypi comparte la ubicación del teléfono operador durante el recorrido activo y borra los puntos al cerrar. La cola de puntos existe en memoria durante la ejecución y admite hasta 720 muestras. Al finalizar durante un corte, se descarta la cola local. Si ya había un envío en curso, Supabase puede confirmarlo antes de procesar el cierre.

Para un emisor dedicado sigue disponible `--dart-define=MAYPI_MODE=operator`, que abre directamente el ingreso de conductor.

Maypi usa las coordenadas ciudadanas para mostrar «Usted está aquí» en el mapa. Android puede consultar su servicio de direcciones para mostrar la calle en Inicio. Si falta la calle, Maypi puede mostrar una vía cercana en Abancay o Tamburco con un extracto local de OpenStreetMap. Maypi no guarda la ubicación ciudadana en Supabase. Si se deniega el permiso, el mapa del camión sigue disponible. Desde Inicio o el control «Usar mi ubicación» se puede volver a intentar.

## Avisos de proximidad en Android

Desde la campana de Inicio, el ciudadano puede marcar un punto fijo o usar su ubicación actual. El círculo tiene un radio de 300 m por defecto y permite elegir 150 o 500 m. El punto que se guarda voluntariamente, el radio y el identificador de instalación de Firebase quedan asociados a su sesión en Supabase. Se puede desactivar el aviso desde la misma pantalla. La posición habitual del ciudadano sigue siendo local al teléfono.

1. Inscribir `com.irissoft.maypi` en un proyecto Firebase de desarrollo, habilitar Cloud Messaging y guardar el archivo de configuración de Android como `android/app/google-services.json`. Gradle lo usa cuando está presente. Sin ese archivo, la aplicación conserva el mapa y explica que los avisos no están configurados.
2. En el Supabase de desarrollo, aplicar [la migración de proximidad](supabase/migrations/20261215000000_maypi_proximity_alerts.sql) después de la de seguimiento. La migración usa PostGIS para evaluar las posiciones confirmadas del camión.
3. Desplegar `maypi-proximity` en el mismo proyecto con `supabase functions deploy maypi-proximity --project-ref <project-ref>`. En los secretos de Edge Functions, configurar `MAYPI_FCM_SERVICE_ACCOUNT` con el JSON de una cuenta de servicio autorizada para enviar por FCM HTTP v1 y `MAYPI_PROXIMITY_WORKER_SECRET` con un valor aleatorio de al menos 32 bytes. Configurar esos valores fuera del repositorio. La función valida el secreto interno para cada llamada.
4. En Vault, guardar el valor del mismo secreto como `maypi_proximity_worker_secret` y la URL HTTPS de la función como `maypi_proximity_worker_url`. Ejecutar [el SQL de programación](supabase/enable_proximity_dispatch.sql). Habilita el procesamiento de la cola cada 10 segundos cuando hay avisos pendientes.
5. En un Android con Google Play Services, abrir la campana, guardar un punto y permitir notificaciones. Desde otro Android, iniciar un recorrido fuera del círculo y entrar. Comprobar que el aviso llega al ciudadano con Maypi abierto, en segundo plano y con la pantalla bloqueada. Al tocarlo, abre el mapa del camión. Probar también un recorrido que empieza dentro y una salida seguida de reentrada. El sonido y la vibración dependen de los ajustes de Android.

Los avisos vencen a los 60 segundos de la posición que los generó. El operador puede seguir publicando posiciones mientras se procesan los avisos. En Supabase Cron se pueden revisar las ejecuciones y en la función se registran los fallos de envío sin incluir coordenadas ni identificadores de instalación.

### Calles de respaldo

El [extracto de calles](assets/map/abancay_streets.json) contiene datos © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), bajo [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Se puede actualizar con los siguientes comandos:

```powershell
curl.exe -fS "https://api.openstreetmap.org/api/0.6/map.json?bbox=-72.919,-13.665,-72.848,-13.607" -o .dart_tool/maypi-osm-streets.json
node tool/prepare_abancay_streets.mjs .dart_tool/maypi-osm-streets.json
```

## Comprobaciones locales

```powershell
flutter analyze
flutter test
npm install --prefix .dart_tool/maypi-sql-test --no-save @electric-sql/pglite
node tool/test_supabase_migration.mjs
npm install --prefix .dart_tool/maypi-sql-test --no-save @electric-sql/pglite @electric-sql/pglite-postgis
node tool/test_proximity_migration.mjs
node --experimental-strip-types --test tool/test_proximity_push.mjs
```

La prueba SQL ejecuta la migración en PostgreSQL embebido con roles de prueba. La verificación de Supabase Auth y Realtime requiere el proyecto de desarrollo.
