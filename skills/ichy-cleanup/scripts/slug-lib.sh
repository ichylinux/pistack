# Session slugs made from titles. Sourced, not executed.
# Bash 3.2. No state, no other library.

claim_slug_ok() {
  local s="$1"
  [[ -n "$s" ]] || return 1
  case "$s" in
    .|..|*/|*\\*|*[[:space:]]*|*[[:cntrl:]]*) return 1 ;;
  esac
  return 0
}

# At most 40 characters. In the C locale ${var:0:n} counts bytes and splits
# UTF-8, so this counts code points. Call it in $(...): it sets LC_ALL=C.
claim_truncate_slug() {
  local s="$1" out="" b o
  local i=0 n=0 len=0 width=0 k=0 co=0
  LC_ALL=C
  len=${#s}
  while [[ "$i" -lt "$len" && "$n" -lt 40 ]]; do
    b="${s:i:1}"
    o=$(printf '%d' "'$b")
    [[ "$o" -ge 0 ]] || o=$((o + 256))
    if [[ "$o" -le 127 ]]; then
      width=1
    elif [[ "$o" -ge 192 && "$o" -le 223 ]]; then
      width=2
    elif [[ "$o" -ge 224 && "$o" -le 239 ]]; then
      width=3
    elif [[ "$o" -ge 240 && "$o" -le 247 ]]; then
      width=4
    else
      break
    fi
    [[ $((i + width)) -le "$len" ]] || break
    k=1
    while [[ "$k" -lt "$width" ]]; do
      co=$(printf '%d' "'${s:i+k:1}")
      [[ "$co" -ge 0 ]] || co=$((co + 256))
      [[ "$co" -ge 128 && "$co" -le 191 ]] || break
      k=$((k + 1))
    done
    [[ "$k" -eq "$width" ]] || break
    out+="${s:i:width}"
    i=$((i + width))
    n=$((n + 1))
  done
  printf '%s' "$out"
}

claim_slug_from_title() {
  local title="$1" slug
  slug="$(
    printf '%s' "$title" |
      tr '[:upper:]' '[:lower:]' |
      tr -s '[:space:]' '-' |
      sed -e 's#[/\\:*?"<>|]#-#g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//'
  )"
  slug="$(claim_truncate_slug "$slug")"
  [[ -n "$slug" ]] || slug="untitled"
  printf '%s\n' "$slug"
}
