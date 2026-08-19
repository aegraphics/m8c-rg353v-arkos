#!/bin/bash
cd /roms/ports/M8

# Limpieza de procesos previos
pkill -f alsaloop 2>/dev/null
sudo pkill -f checknswitchforusbdac.sh 2>/dev/null

# Asegurar que la salida de audio apunte al códec interno (card 0)
sed -i '/hw:[0-9]/s//hw:0/' /home/ark/.asoundrc /home/ark/.asoundrcbak

# Bloquear CPU en modo performance
echo performance | sudo tee /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor > /dev/null 2>&1
echo performance | sudo tee /sys/devices/system/cpu/cpu4/cpufreq/scaling_governor > /dev/null 2>&1

# Detectar dinámicamente el número de tarjeta de la M8
M8_CARD=$(awk '/M8/{print $1; exit}' /proc/asound/cards)

# Iniciar puente de audio M8 -> altavoz interno (si se detectó la tarjeta)
if [ -n "$M8_CARD" ]; then
  alsaloop -C hw:${M8_CARD},0 -P default -t 50000 -S 1 -d
  sleep 1
fi

# Ejecutar m8c (con audio_enabled=false para no competir con alsaloop)
./m8c > /roms/ports/M8/m8c_log.txt 2>&1

# Detener el puente de audio al salir
pkill -f alsaloop 2>/dev/null

# Restaurar CPU governor
echo ondemand | sudo tee /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor > /dev/null 2>&1
echo ondemand | sudo tee /sys/devices/system/cpu/cpu4/cpufreq/scaling_governor > /dev/null 2>&1
