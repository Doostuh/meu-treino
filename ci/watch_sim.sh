#!/bin/bash
# Roda a versão de demonstração do app do relógio no simulador e tira capturas de cada tela.
cd /app/watch
mkdir -p /app/shots
monkeyc -f demo.jungle -d fr245m -o /tmp/demo.prg -y /app/ci/garmin_dev_key.der -l 0 2>&1 | tail -5
export DISPLAY=:1
Xvfb :1 -screen 0 1280x1024x24 >/dev/null 2>&1 &
sleep 2
simulator >/dev/null 2>&1 &
sleep 8
monkeydo /tmp/demo.prg fr245m > /app/shots/log.txt 2>&1 &
sleep 4
java /app/ci/Shot.java /app/shots 14 2>&1 | tail -3
sleep 1
echo "---- log do simulador ----"; cat /app/shots/log.txt
