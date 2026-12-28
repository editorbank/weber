
set -xeu
cd "$(dirname "$0")"
pid=$(cat $0.pid.log||true)
[ -z "$pid" ] || kill $pid
python3 -B -m http.server 8888 1>&2 2>$0.out.log &
echo "$!" > $0.pid.log
