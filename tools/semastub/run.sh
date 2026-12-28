#!/bin/sh
set -xeu
cd "$(dirname "$0")"
pid=$(cat $0.pid.log||true)
[ -z "$pid" ] || kill $pid
python3 -B -u server.py 1>&2 2>$0.out.log &
echo "$!" > $0.pid.log
