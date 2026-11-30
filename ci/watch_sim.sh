#!/bin/bash
# (dentro do contêiner) compila a demonstração e roda no simulador, na tela :1 do host.
cd /app/watch
monkeyc -f demo.jungle -d fr245m -o /tmp/demo.prg -y /app/ci/garmin_dev_key.der -l 0 2>&1 | tail -3
simulator >/dev/null 2>&1 &
sleep 8
touch /app/shots/ready
monkeydo /tmp/demo.prg fr245m > /app/shots/log.txt 2>&1 &
sleep 52
