# Утилита формирования файла nginx.conf по секциям переданным в параметрах
set -euo pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

NGINX_RUN_DEBUG="${NGINX_RUN_DEBUG:-}"

features_args=(nginx "$@")
features=()
for feature in "${features_args[@]}" ; do
  if [ "$(dirname "$feature")/$(basename "$feature")" != "$feature" ] ; then
    # когда передаётся только имя без пути, добавляем путь по умолчанию
    features+=("$APP_DIR/nxcfg/$feature")
  else
    features+=("$feature")
  fi
done

# Проверяем наличие всех директорий
for feature in "${features[@]}" ; do
  if [ ! -d "$feature" ] ; then
    log_error "$0: Not exist nxcfg-directory \"$feature\""
  fi
done

sections=(main http server location)
# Вывод открывающих секций
for section in "${sections[@]}" ; do
  #echo "#${section} ..."
  for feature in "${features[@]}" ; do
    feature_section_file="${feature}/${section}.conf"
      [ -z "$NGINX_RUN_DEBUG" ] || echo "                             #--- from $feature_section_file: ---#"
    if [ -f "$feature_section_file" ] ; then
      cat "$feature_section_file"
      #echo "#${feature}_${section} end"
    fi
  done
done
# Вывод закрывающих секций в обратном порядке
for ((i=${#sections[@]}-1; i>=0; i--)); do
  section="${sections[i]}"
  for ((j=${#features[@]}-1; j>=0; j--)); do
    feature="${features[j]}"
    feature_section_file="${feature}/${section}-e.conf"
      [ -z "$NGINX_RUN_DEBUG" ] || echo "                             #--- from $feature_section_file: ---#"
    if [ -f "$feature_section_file" ] ; then
      cat "$feature_section_file"
      #echo "#${feature}_${section} end"
    fi
  done
done
