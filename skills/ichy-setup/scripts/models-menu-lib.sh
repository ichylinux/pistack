# The numbered menus of ichy-setup.
# Sourced by ichy-models.sh, not executed, and not used alone: it uses the
# constants, die, and HOST of ichy-models.sh and functions of the other
# models-*-lib.sh. Bash 3.2.

menu_usage() {
  cat >&2 <<'MENU'
usage: ichy-models.sh menu build   [--save <file>]
       ichy-models.sh menu resolve --answer "<answer>" --from <file>
       ichy-models.sh menu values <language|max_effort> [--save <file>]
       ichy-models.sh menu resolve-value --answer "<answer>" --from <file>
       ichy-models.sh menu models [--save <file>]
       ichy-models.sh menu entries --name <model name> [--save <file>]
       ichy-models.sh menu resolve-list --answer "<answer>" --from <file>
MENU
}

menu_trim_answer() { # <answer>
  local t wide
  t="$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  wide=$'\xe3\x80\x80'
  printf '%s' "${t//$wide/ }" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

menu_reprompt() {
  printf 'reprompt\n'
  exit 1
}

menu_parse_single_number() { # <trimmed answer> <max>
  local numbers="$1" max="$2" n sep wide
  wide=$'\xe3\x80\x80'
  numbers="$(printf '%s' "${numbers//$wide/ }" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  sep='([[:space:]]*(,|，|、|・|と|-|~|〜|～)[[:space:]]*|[[:space:]]+)'
  if [[ "$numbers" =~ ^[0-9]+\.?(${sep}[0-9]+\.?)+$ ]]; then
    printf 'multiple\n'
    exit 1
  fi
  if [[ ! "$numbers" =~ ^[0-9]+\.?$ ]]; then
    menu_reprompt
  fi
  n="${numbers%.}"
  n=$((10#$n))
  if ((n < 1 || n > max)); then
    menu_reprompt
  fi
  printf '%s\n' "$n"
}

menu_list_pool_item() {
  field_of_host "$HOST"
}

cmd_menu_build() {
  local save="" out field item
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  field="$(menu_list_pool_item)"
  {
    printf 'host=%s\n' "$HOST"
    printf '1\t%s\tモデル一覧（このハーネス）\n' "$field"
    printf '2\tlanguage\tプロンプトの言語\n'
    printf '3\tmax_effort\tエフォート上限\n'
    printf '4\tadr\tADR の翻訳設定\n'
    printf '5\tmachine_name\tホスト名（claim とロックの判定に使う）\n'
  } | {
    if [[ -n "$save" ]]; then
      tee "$save" || {
        printf 'ichy-models: cannot write %s\n' "$save" >&2
        exit 3
      }
    else
      cat
    fi
  }
}

cmd_menu_resolve() {
  local answer="" from="" trimmed="" n line host_line=0
  local -a rows=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --answer)
        [[ $# -ge 2 ]] || die "--answer needs a value"
        answer="$2"
        shift 2
        ;;
      --from)
        [[ $# -ge 2 ]] || die "--from needs a value"
        from="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$answer" && -n "$from" ]] || {
    menu_usage
    exit 2
  }
  [[ -f "$from" ]] || die "no saved menu: $from"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^host= ]]; then
      host_line=1
      continue
    fi
    [[ -n "$line" ]] || continue
    rows+=("$line")
  done <"$from"
  [[ ${#rows[@]} -gt 0 ]] || menu_reprompt
  trimmed="$(menu_trim_answer "$answer")"
  # On failure $n holds the multiple or reprompt word.
  n="$(menu_parse_single_number "$trimmed" "${#rows[@]}")" || {
    printf '%s\n' "$n"
    exit 1
  }
  IFS=$'\t' read -r _num item label <<<"${rows[n - 1]}"
  printf 'item=%s\tlabel=%s\n' "$item" "$label"
}

menu_values_validate_stored() { # <language|max_effort>
  local kind="$1" stored
  [[ "$CONFIG_STATE" == ok && "$CONFIG_FORMAT" == v2 ]] || return 0
  case "$kind" in
    language)
      stored_language >/dev/null || return 0
      while IFS= read -r stored; do
        if ! is_language "$stored"; then
          printf 'ichy-models: invalid language: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
          exit 2
        fi
      done < <(stored_language_values)
      ;;
    max_effort)
      stored_max_effort >/dev/null || return 0
      while IFS= read -r stored; do
        if ! is_max_effort "$stored"; then
          printf 'ichy-models: invalid max_effort: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
          exit 2
        fi
      done < <(stored_max_effort_values)
      ;;
  esac
}

cmd_menu_values() {
  local kind="" save="" effective p n=0 level
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      language | max_effort)
        [[ -z "$kind" ]] || die "duplicate kind: $1"
        kind="$1"
        shift
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$kind" ]] || {
    menu_usage
    exit 2
  }
  config_readable_or_die
  menu_values_validate_stored "$kind"
  case "$kind" in
    language)
      effective="$(effective_language)"
      {
        printf 'kind=language\n'
        if [[ "$effective" == ja ]]; then p='*'; else p=' '; fi
        printf '%s1\tja\t日本語（ja）\n' "$p"
        if [[ "$effective" == en ]]; then p='*'; else p=' '; fi
        printf '%s2\ten\t英語（en）\n' "$p"
        printf ' 3\treset\t既定に戻す（キーを削除。未設定は ja）\n'
      } | {
        if [[ -n "$save" ]]; then
          tee "$save" || {
            printf 'ichy-models: cannot write %s\n' "$save" >&2
            exit 3
          }
        else
          cat
        fi
      }
      ;;
    max_effort)
      effective="$(effective_max_effort)"
      {
        printf 'kind=max_effort\n'
        n=0
        for level in $THINKING_LEVELS; do
          n=$((n + 1))
          if [[ "$effective" == "$level" ]]; then p='*'; else p=' '; fi
          printf '%s%d\t%s\t%s\n' "$p" "$n" "$level" "$level"
        done
        n=$((n + 1))
        printf ' %d\treset\t既定に戻す（キーを削除。未設定は high）\n' "$n"
      } | {
        if [[ -n "$save" ]]; then
          tee "$save" || {
            printf 'ichy-models: cannot write %s\n' "$save" >&2
            exit 3
          }
        else
          cat
        fi
      }
      ;;
  esac
}

cmd_menu_resolve_value() {
  local answer="" from="" trimmed="" n line kind="" 
  local -a rows=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --answer)
        [[ $# -ge 2 ]] || die "--answer needs a value"
        answer="$2"
        shift 2
        ;;
      --from)
        [[ $# -ge 2 ]] || die "--from needs a value"
        from="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$answer" && -n "$from" ]] || {
    menu_usage
    exit 2
  }
  [[ -f "$from" ]] || die "no saved menu: $from"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^kind= ]]; then
      kind="${line#kind=}"
      continue
    fi
    [[ -n "$line" ]] || continue
    rows+=("$line")
  done <"$from"
  [[ -n "$kind" && ${#rows[@]} -gt 0 ]] || menu_reprompt
  trimmed="$(menu_trim_answer "$answer")"
  # On failure $n holds the multiple or reprompt word.
  n="$(menu_parse_single_number "$trimmed" "${#rows[@]}")" || {
    printf '%s\n' "$n"
    exit 1
  }
  line="${rows[n - 1]}"
  line="$(printf '%s' "$line" | sed 's/^[* ]//')"
  IFS=$'\t' read -r _num code label <<<"$line"
  if [[ "$code" == reset ]]; then
    printf 'reset=yes\n'
  else
    printf 'value=%s\n' "$code"
  fi
}

# The stored list of the host, one entry per line, checked like get. Prints
# nothing when the list is unset.
menu_stored_entries() {
  local field value
  field="$(field_of_host "$HOST")"
  v2_list_valid_or_die "$field"
  value="$(read_value "$field")" || return 0
  value="$(normalize_list "$field" "$value")" || die "invalid $field: $value"
  printf '%s\n' "$value" | tr ',' '\n'
}

# Save first, then print: a failed save shows no list to answer.
menu_emit_list() { # <text> <save file or empty>
  if [[ -n "$2" ]]; then
    { printf '%s\n' "$1" >"$2"; } 2>/dev/null || die "cannot write $2"
  fi
  printf '%s\n' "$1"
}

cmd_menu_models() {
  local save="" stored rows out
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 && -n "$2" ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  config_readable_or_die
  stored="$(menu_stored_entries)" || exit $?
  rows="$(cmd_candidates)" || exit $?
  if [[ -z "$rows" ]]; then
    printf 'ichy-models: no model candidates\n' >&2
    exit 3
  fi
  # The first input is the stored list, the second the candidates.
  out="$(LC_ALL=C awk -v host="$HOST" "$AWK_MODEL_NAME"'
    FNR == NR {
      if ($0 == "") next
      entries++
      if (host == "pi") sub(/^[^\/]*\//, "")
      else sub(/^cursor-/, "")
      current[model_name($0)] = 1
      next
    }
    FNR == 1 { print "kind=models" }
    {
      split($0, cols, "\t")
      mark = (cols[1] in current) ? "*" : " "
      print mark FNR "\t" $0
      last = FNR
    }
    END {
      mark = entries ? " " : "*"
      last++
      print mark last "\t-\t一覧なし"
    }
  ' <(printf '%s\n' "$stored") <(printf '%s\n' "$rows"))"
  menu_emit_list "$out" "$save"
}

cmd_menu_entries() {
  local save="" name="" stored rows out
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 && -n "$2" ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      --name)
        [[ $# -ge 2 ]] || die "--name needs a value"
        name="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$name" ]] || {
    menu_usage
    exit 2
  }
  config_readable_or_die
  stored="$(menu_stored_entries)" || exit $?
  rows="$(cmd_candidates --name "$name" --annotate)" || exit $?
  if [[ -z "$rows" ]]; then
    printf 'ichy-models: no candidates for the model name: %s\n' "$name" >&2
    exit 3
  fi
  out="$(LC_ALL=C awk -F '\t' -v host="$HOST" '
    FNR == NR { current[$0] = 1; next }
    FNR == 1 { print "kind=entries" }
    {
      entry = (host == "pi") ? $1 "/" $2 : $1
      mark = (entry in current) ? "*" : " "
      print mark FNR "\t" entry "\t[" $NF "]"
    }
  ' <(printf '%s\n' "$stored") <(printf '%s\n' "$rows"))"
  menu_emit_list "$out" "$save"
}

cmd_menu_resolve_list() {
  local answer="" from="" kind="" line rest sep piece n code _num _label out="" none=0 picked=0
  local -a rows=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --answer)
        [[ $# -ge 2 ]] || die "--answer needs a value"
        answer="$2"
        shift 2
        ;;
      --from)
        [[ $# -ge 2 ]] || die "--from needs a value"
        from="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$answer" && -n "$from" ]] || {
    menu_usage
    exit 2
  }
  [[ -f "$from" && -r "$from" ]] || die "no saved menu: $from"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$kind" ]]; then
      kind="$line"
      continue
    fi
    [[ -z "$line" ]] || rows+=("$line")
  done <"$from"
  [[ "$kind" == kind=models || "$kind" == kind=entries ]] && [[ ${#rows[@]} -gt 0 ]] ||
    die "not a saved model list menu: $from"
  kind="${kind#kind=}"

  rest="$(menu_trim_answer "$answer")"
  sep='([[:space:]]*(,|，|、|・|と)[[:space:]]*|[[:space:]]+)'
  [[ "$rest" =~ ^[0-9]+\.?(${sep}[0-9]+\.?)*$ ]] || menu_reprompt
  # Only digits, dots and separators are left, so every digit run is a number.
  while [[ "$rest" =~ ([0-9]+) ]]; do
    piece="${BASH_REMATCH[1]}"
    rest="${rest#*"$piece"}"
    while [[ "$piece" == 0?* ]]; do piece="${piece#0}"; done
    # A longer number is out of range, and could overflow the comparison.
    [[ ${#piece} -le 9 ]] || menu_reprompt
    n="$piece"
    ((n >= 1 && n <= ${#rows[@]})) || menu_reprompt
    IFS=$'\t' read -r _num code _label <<<"${rows[n - 1]# }"
    picked=$((picked + 1))
    if [[ "$kind" == models && "$code" == - ]]; then
      none=1
    elif [[ "$kind" == models ]]; then
      out="${out}name=$code$NL"
    elif [[ "$NL$out" != *"${NL}entry=$code$NL"* ]]; then
      out="${out}entry=$code$NL"
    fi
  done
  if [[ "$none" -eq 1 ]]; then
    # No list and a model contradict each other: never clear the list on that.
    [[ "$picked" -eq 1 ]] || menu_reprompt
    out="none=yes$NL"
  fi
  printf '%s' "$out"
}

cmd_menu() {
  local sub="${1:-}"
  shift || true
  case "$sub" in
    build) cmd_menu_build "$@" ;;
    resolve) cmd_menu_resolve "$@" ;;
    values) cmd_menu_values "$@" ;;
    resolve-value) cmd_menu_resolve_value "$@" ;;
    models) cmd_menu_models "$@" ;;
    entries) cmd_menu_entries "$@" ;;
    resolve-list) cmd_menu_resolve_list "$@" ;;
    "")
      menu_usage
      exit 2
      ;;
    *)
      die "unknown menu subcommand: $sub"
      ;;
  esac
}
