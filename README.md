# M8c en Anbernic RG353V (ArkOS)

Port funcional del cliente [m8c](https://github.com/laamaa/m8c) (Dirtywave M8 Headless Client) para Anbernic RG353V corriendo ArkOS 2.0, ejecutable desde el menú nativo EmulationStation → Ports → M8.

## Estado: ✅ Funcional

- ✅ Firmware M8 9.5.2c y otras versiones (probado con varias Teensy)
- ✅ Ejecuta desde EmulationStation → Ports → M8
- ✅ Controles adaptados a RG353V
- ✅ Audio estable, sin crackles (vía alsaloop)
- ✅ Cambio automático altavoz/audífonos
- ✅ Robusto ante cambio de Teensy o reinicio de consola

## Hardware y sistema

- **Consola:** Anbernic RG353V
- **M8 Headless:** Teensy 4.1 con firmware headless (probado con 9.5.2c)
- **Sistema:** ArkOS 2.0 (Ubuntu 19.10 "Eoan", kernel 4.19.172, aarch64)

## Contenido de este repositorio
m8c -> Binario compilado (m8c v1.7.10, SDL2, ARM64)
gamecontrollerdb.txt -> Base de datos de mapeo de gamepad (de laamaa/m8c)
M8.sh -> Script de lanzamiento para EmulationStation/Ports
system_configs/
asoundrc -> Config ALSA activa (modo altavoz)
asoundrc-hp -> Config ALSA para modo audífonos (usada por hpwatchdaemon.sh)
asoundrcbak -> Plantilla que hpwatchdaemon.sh copia a asoundrc en modo altavoz
m8c_config.ini -> Config final de m8c (audio, controles, gráficos)
config.c.patched -> Código fuente de config.c de m8c con el fix de LINELEN (ver abajo)


## Instalación en una RG353V nueva

1. Copiar `m8c` y `gamecontrollerdb.txt` a `/roms/ports/M8/` en la consola.
2. Copiar `M8.sh` a `/roms/ports/M8.sh` y darle permisos de ejecución: `chmod +x /roms/ports/M8.sh`
3. Agregar el usuario `ark` al grupo `dialout` (necesario para acceso al puerto serial de la Teensy):
```bash
   sudo usermod -aG dialout ark
```
   (requiere reiniciar sesión/consola para tomar efecto)
4. Copiar `system_configs/m8c_config.ini` a `/home/ark/.local/share/m8c/config.ini`
5. Reiniciar EmulationStation para que aparezca el port "M8" en Ports.

**Nota:** el binario es ARM64, compilado contra Ubuntu 19.10. Debería funcionar directamente en otra RG353V/RG353VS/RG353M con la misma versión de ArkOS. En otro hardware o versión de ArkOS distinta, puede requerir recompilar (ver sección de compilación abajo).

## Controles configurados

| Botón físico | Función M8 |
|---|---|
| A | EDIT |
| B | OPTION |
| X | PLAY |
| Y | SHIFT |
| R1 + Y | Refrescar pantalla (reset display) |
| SELECT + Y | Salir de m8c |

## Problemas encontrados y soluciones (bitácora de debugging)

Esta sección documenta cada problema real que apareció durante el desarrollo, para referencia futura.

### 1. m8c requiere SDL3 en versiones recientes (main branch)

El repo `laamaa/m8c` migró de SDL2 a SDL3 en la versión `v2.0.0`. Ubuntu 19.10 (base de ArkOS) no tiene paquete de SDL3 disponible, y compilarlo desde cero en ARM es complejo.

**Solución:** usar el tag `v1.7.10`, la última versión estable basada en SDL2:
```bash
git clone https://github.com/laamaa/m8c.git
cd m8c
git checkout v1.7.10
git submodule update --init --recursive
```

### 2. Dependencias de compilación corruptas/incompletas

Al instalar `libsdl2-dev`, `libserialport-dev`, `libc6-dev`, `linux-libc-dev` vía apt, dpkg registraba los paquetes como instalados pero los headers no existían físicamente en disco (causa exacta no determinada — posible corrupción de imagen base de ArkOS).

**Solución:** reinstalar forzando extracción:
```bash
sudo apt install --reinstall -y libsdl2-dev libserialport-dev libc6-dev linux-libc-dev
```

### 3. Bug de truncamiento en config.ini (LINELEN=50)

`m8c` reescribe su `config.ini` en cada arranque. El buffer de cada línea está hardcodeado a 50 caracteres (`src/config.c`), insuficiente para el nombre completo de dispositivo de audio de esta consola (`rockchip,rk817-codec, fe410000.i2s-rk817-hifi rk817-hifi-0`, ~75 caracteres). Esto truncaba y corrompía el archivo en cada arranque, fusionando la línea con el siguiente header de sección `[keyboard]`.

**Solución:** parche al código fuente antes de compilar:
```bash
sed -i 's/const unsigned int LINELEN = 50;/const unsigned int LINELEN = 100;/' src/config.c
```
(ver `system_configs/config.c.patched` para el archivo completo ya parcheado)

### 4. Permisos de puerto serial

`/dev/ttyACM0` pertenece al grupo `dialout`; el usuario `ark` no estaba en ese grupo por defecto.

**Solución:**
```bash
sudo usermod -aG dialout ark
```
(requiere reiniciar sesión)

### 5. Mapeo de botones: joystick crudo vs GameController API

m8c usa la API `SDL_GameController` de SDL (no la API de joystick crudo). Los índices de botón son distintos entre ambas APIs. Se determinaron los valores reales con una herramienta de diagnóstico ad-hoc (ver Anexo A).

Valores reales confirmados para el gamepad `retrogame_joypad` de la RG353V vía GameController API:
- A=0, B=1, X=2, Y=3, L1=9, R1=10, SELECT(back)=4, START=6
- L2/R2 son ejes analógicos (axis 4 y 5), no botones — **no compatibles** con `gamepad_reset` de m8c (que solo acepta botón digital). Se usó R1 en su lugar.

### 6. Audio: crackle con ruteo directo SDL

Con `audio_enabled=true` en m8c (ruteo de audio interno vía SDL, M8 USB → códec interno), se percibía crackle mínimo pero persistente, incluso ajustando `audio_buffer_size`. Causa: desincronización de relojes de hardware entre el USB de la M8 y el códec interno rk817 (dos dominios de reloj independientes).

**Solución:** usar `alsaloop` en vez del ruteo SDL directo (mejor manejo de resampling/sync):
```bash
alsaloop -C hw:<CARD_M8>,0 -P default -t 50000 -S 1 -d
```
Con `audio_enabled=false` en `config.ini` de m8c (para no competir por el dispositivo de captura).

### 7. Audio: silencio total, causa real (la más importante)

Tras resolver el crackle, apareció silencio total intermitente. Causa raíz, en cascada:

- ArkOS usa `~/.asoundrc` (prioridad sobre `/etc/asound.conf`) para la configuración de audio activa.
- Dos demonios de ArkOS corren en background (lanzados por cron, ver `crontab`/`systemctl status cron`):
  - **`/usr/local/bin/hpwatchdaemon.sh`**: vigila `dmesg` para detectar conexión/desconexión de audífonos, y copia `~/.asoundrcbak` → `~/.asoundrc` (modo altavoz) o `~/.asoundrc-hp` → `~/.asoundrc` (modo audífonos).
  - **`/usr/local/bin/checknswitchforusbdac.sh`**: detecta dispositivos de audio USB nuevos (pensado para DACs externos legítimos) y reescribe `~/.asoundrc`/`~/.asoundrcbak` para enrutar el audio hacia ellos.
- **El problema:** la Teensy M8 se presenta como interfaz de audio USB. `checknswitchforusbdac.sh` la confunde con un DAC externo y reconfigura el sistema para usarla como salida de audio general — sobrescribiendo nuestra configuración cada vez que se conecta una M8 (nueva o reconectada).
- Además, la plantilla de fábrica `~/.asoundrcbak` (usada en modo altavoz) tenía un bug preexistente apuntando a `hw:2,0` en vez del códec interno `hw:0,0`.

**Solución aplicada en `M8.sh`** (ver script): al iniciar M8,
1. Matar `checknswitchforusbdac.sh` (`sudo pkill -f checknswitchforusbdac.sh`) para que no reconfigure el audio mientras se usa M8.
2. Corregir dinámicamente `~/.asoundrc` y `~/.asoundrcbak` para que apunten siempre a `hw:0` (códec interno): `sed -i '/hw:[0-9]/s//hw:0/' ~/.asoundrc ~/.asoundrcbak`
3. Detectar dinámicamente el número de tarjeta de audio de la M8 (cambia según orden de conexión): `awk '/M8/{print $1; exit}' /proc/asound/cards`
4. Lanzar `alsaloop` apuntando a esa tarjeta detectada.

**Nota:** el demonio `checknswitchforusbdac.sh` no se reinicia automáticamente durante la sesión tras matarlo (no es un servicio systemd con auto-restart, sino un proceso hijo de cron con `@reboot`), así que solo vuelve a activarse en el siguiente reinicio completo de la consola — momento en el que `M8.sh` lo vuelve a matar al iniciar M8.

### 8. Rutas gráficas (GBM)

Aparece consistentemente en el log: `ERROR: Could not lock GBM surface front buffer`. No impide el funcionamiento (m8c sigue renderizando correctamente vía otra vía de framebuffer) — parece ser un mensaje de advertencia no bloqueante relacionado con cómo EmulationStation retiene cierto contexto de DRM. No requirió solución adicional.

## Compilación desde cero (si hace falta recompilar)

```bash
# Dependencias
sudo apt update && sudo apt install -y git gcc pkg-config make libsdl2-dev libserialport-dev

# Clonar y checkout versión SDL2
git clone https://github.com/laamaa/m8c.git
cd m8c
git checkout v1.7.10
git submodule update --init --recursive

# Parche LINELEN (ver problema #3 arriba)
sed -i 's/const unsigned int LINELEN = 50;/const unsigned int LINELEN = 100;/' src/config.c

# Compilar
make

# El binario queda en ./m8c
```

## Pendientes / posibles mejoras futuras

- Optimización de batería/rendimiento más allá del CPU governor.
- Investigar si el error "Could not lock GBM surface front buffer" tiene una causa/solución más limpia.
- Evaluar si al actualizar ArkOS los demonios `hpwatchdaemon.sh`/`checknswitchforusbdac.sh` cambian de comportamiento (revisar de nuevo tras cualquier actualización de ArkOS).

## Créditos

- [laamaa/m8c](https://github.com/laamaa/m8c) — cliente m8c base
- [Dirtywave](https://dirtywave.com/) — M8 Tracker y firmware headless
- Comunidad de ports M8 en ArkOS/RG353 (jasonporritt/rg351_m8c, totoetlititi/m8c_launcher, miotislucifugis/m8c_arkOs_4.0) como referencia inicial de enfoque
