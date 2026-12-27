# Утилита формирования файла nginx.conf по секциям переданным в параметрах
set -euo pipefail
APP_DIR="$(dirname $0)" ; source $APP_DIR/loglib.sh

print_file() {
  [ -z "${NGINX_RUN_DEBUG:-}" ] || echo "                                         #----- $1"
  cat "$1"
  #допечатать последний перевод строки если в файле его нет.
  [ -z "$( tail -c 1 "$1" )" ] || echo
}

parse_features() {
  features_args=(nginx $*)
  features=()
  for feature in "${features_args[@]}" ; do
    if [ "$(dirname "$feature")/$(basename "$feature")" != "$feature" ] ; then
      # когда передаётся только имя без пути, добавляем путь по умолчанию
      features+=("$APP_DIR/features/$feature")
    else
      features+=("$feature")
    fi
  done

  # Проверяем наличие всех директорий на наличие и ругаемся что указана не сущесвующая
  for feature in "${features[@]}" ; do
    if [ ! -d "$feature" ] ; then
      log_error "$0: Not exist nxcfg-directory \"$feature\""
    fi
  done
}

conf_print() {
  sections=(main http server location)
  # Вывод открывающих секций из файлов ${section}.conf
  for section in "${sections[@]}" ; do
    #echo "#${section} ..."
    for feature in "${features[@]}" ; do
      feature_section_file="${feature}/${section}.conf"
      if [ -f "$feature_section_file" ] ; then
        print_file "$feature_section_file"
      fi
    done
  done
  # Вывод закрывающих секций в обратном порядке из файлов ${section}-e.conf
  for ((i=${#sections[@]}-1; i>=0; i--)); do
    section="${sections[i]}"
    for ((j=${#features[@]}-1; j>=0; j--)); do
      feature="${features[j]}"
      feature_section_file="${feature}/${section}-e.conf"
      if [ -f "$feature_section_file" ] ; then
        print_file "$feature_section_file"
      fi
    done
  done
}

weber_feature_enabled() {
  local name="$1" f
  for f in "${features[@]}" ; do
    [ "$(basename "$f")" = "$name" ] && return 0
  done
  return 1
}

init_scan_for() {
  # Вывод обшего скрипта инициализации фич из файлов init.sh
  for feature in "${features[@]}" ; do
    feature_section_file="${feature}/init.sh"
    if [ -f "$feature_section_file" ] ; then
      case "${1:-}" in
        print)
          print_file "$feature_section_file"
          ;;
        execute)
          source "$feature_section_file"
          ;;
      esac
    fi
  done
}

main() {
  cmd="${1:-}"
  [ -z "${cmd}" ] || shift 1

  case "${cmd}" in
    conf_print)
      parse_features $*
      conf_print
      ;;
    init_exec)
      parse_features $*
      init_scan_for execute
      ;;
    init_print)
      parse_features $*
      init_scan_for print
      ;;
    *)
      log_error "$0 \"${cmd}\" - Unknown command! Use: $(basename $0) {conf_print|init_exec|init_print} [ feature1 [ feature2 [...]]]"
      exit 1
      ;;
  esac
}

main "$@"