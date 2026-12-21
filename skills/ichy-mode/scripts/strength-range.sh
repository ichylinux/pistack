#!/usr/bin/env bash
# Narrow a list of models to a role's strength range, relative to the PdM model.
#
#   strength-range.sh filter --role <implementer|reviewer|techlead|staff>
#       --entries "<entry>,<entry>,..." [--label <entry>=<weaker|same|stronger>]...
#       [--exclude <entry>]... [--count <n>]
#
# The range comes from `ichy-models.sh range <role>` (min, max, apply). The
# caller (the PdM) labels each entry against the baseline: weaker, same, or
# stronger. This script holds no strength table; it only compares labels with
# the range. An entry is a model list entry (provider/model or slug) or inherit.
#
# Without --count, the entries left after --exclude are printed one per line,
# in list order:
#   - apply=no (no baseline): every entry, unchanged.
#   - otherwise the entries whose label is inside min..max, and the entries
#     with no label (the caller did not call them out of range).
#   - when none is inside, the labelled entries closest to the baseline
#     (same is 0 away, weaker and stronger are 1 away), in list order.
# With --count <n>, min(n, entries left) entries are printed: the entries
# inside the range in list order, then the others closest to the baseline
# first (a tie keeps list order). With apply=no, the first n.
# stderr gets one line: strength-range: mode=<off|in-range|nearest>.
#
# Exit: 0 printed / 1 no entry left / 2 usage (unknown label, a label for an
# entry not in the list, a repeated label, a bad count, pdm, or a bad range).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODELS="${ICHY_MODELS_SH:-$SCRIPT_DIR/../../ichy-setup/scripts/ichy-models.sh}"

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die() {
  printf 'strength-range: %s\n' "$*" >&2
  exit 2
}

rank() { # <label>
  case "$1" in
    weaker) printf '0\n' ;;
    same) printf '1\n' ;;
    stronger) printf '2\n' ;;
    *) return 1 ;;
  esac
}

trim() {
  local v="$1"
  while [[ "$v" == [[:space:]]* ]]; do v="${v#?}"; done
  while [[ "$v" == *[[:space:]] ]]; do v="${v%?}"; done
  printf '%s' "$v"
}

cmd_filter() {
  local role="" entries_raw="" count="" rest e item lbl range_out
  local smin="" smax="" apply="" rmin rmax r d mode
  local -a entries=() labels_e=() labels_l=() excludes=() left=() out=()
  local i j found

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --role)
        [[ $# -ge 2 ]] || die "--role needs a value"
        role="$2"; shift 2 ;;
      --entries)
        [[ $# -ge 2 ]] || die "--entries needs a value"
        entries_raw="$2"; shift 2 ;;
      --label)
        [[ $# -ge 2 ]] || die "--label needs a value"
        item="$2"
        [[ "$item" == *=* ]] || die "--label needs <entry>=<label>: $item"
        labels_e+=("$(trim "${item%=*}")")
        labels_l+=("$(trim "${item##*=}")")
        shift 2 ;;
      --exclude)
        [[ $# -ge 2 ]] || die "--exclude needs a value"
        excludes+=("$(trim "$2")"); shift 2 ;;
      --count)
        [[ $# -ge 2 ]] || die "--count needs a value"
        count="$2"; shift 2 ;;
      -h | --help) usage; exit 0 ;;
      *) die "unknown option: $1" ;;
    esac
  done

  case "$role" in
    implementer | reviewer | techlead | staff) ;;
    pdm) die "pdm has no strength range (the PdM model is the baseline)" ;;
    *) die "unknown role: ${role:-<empty>}" ;;
  esac
  [[ -n "$(trim "$entries_raw")" ]] || die "--entries is required"
  if [[ -n "$count" ]]; then
    [[ "$count" =~ ^[1-9][0-9]*$ ]] || die "invalid count: $count"
  fi

  rest="$entries_raw"
  while true; do
    e="$(trim "${rest%%,*}")"
    if [[ "$rest" == *","* ]]; then rest="${rest#*,}"; else rest=""; fi
    [[ -n "$e" ]] || die "--entries has an empty entry"
    entries+=("$e")
    [[ -n "$rest" ]] || break
  done

  i=0
  while [[ $i -lt ${#labels_e[@]} ]]; do
    rank "${labels_l[$i]}" >/dev/null || die "invalid label: ${labels_l[$i]} (expected: weaker same stronger)"
    found=0
    for e in "${entries[@]}"; do [[ "$e" == "${labels_e[$i]}" ]] && found=1; done
    [[ "$found" -eq 1 ]] || die "label for an entry not in the list: ${labels_e[$i]}"
    j=0
    while [[ $j -lt $i ]]; do
      [[ "${labels_e[$j]}" != "${labels_e[$i]}" ]] || die "repeated label: ${labels_e[$i]}"
      j=$((j + 1))
    done
    i=$((i + 1))
  done

  if ! range_out="$("$MODELS" range "$role")"; then
    die "cannot read the range of $role"
  fi
  smin="$(printf '%s\n' "$range_out" | sed -n 's/^min=//p')"
  smax="$(printf '%s\n' "$range_out" | sed -n 's/^max=//p')"
  apply="$(printf '%s\n' "$range_out" | sed -n 's/^apply=//p')"
  rmin="$(rank "$smin")" || die "bad range min: $smin"
  rmax="$(rank "$smax")" || die "bad range max: $smax"

  for e in "${entries[@]}"; do
    found=0
    for item in ${excludes[@]+"${excludes[@]}"}; do [[ "$item" == "$e" ]] && found=1; done
    [[ "$found" -eq 1 ]] || left+=("$e")
  done
  if [[ ${#left[@]} -eq 0 ]]; then
    printf 'strength-range: no entry left\n' >&2
    exit 1
  fi

  label_of() { # <entry>; prints the label or nothing
    local k=0
    while [[ $k -lt ${#labels_e[@]} ]]; do
      if [[ "${labels_e[$k]}" == "$1" ]]; then
        printf '%s\n' "${labels_l[$k]}"
        return 0
      fi
      k=$((k + 1))
    done
  }
  in_range() { # <entry>
    local l r0
    l="$(label_of "$1")"
    [[ -n "$l" ]] || return 0
    r0="$(rank "$l")"
    [[ "$r0" -ge "$rmin" && "$r0" -le "$rmax" ]]
  }
  distance() { # <entry>; 0 or 1 (unlabelled entries are in range and never asked)
    local l
    l="$(label_of "$1")"
    if [[ "$l" == "same" || -z "$l" ]]; then printf '0\n'; else printf '1\n'; fi
  }

  if [[ "$apply" != "yes" ]]; then
    mode=off
    out=("${left[@]}")
  else
    for e in "${left[@]}"; do
      if in_range "$e"; then out+=("$e"); fi
    done
    if [[ ${#out[@]} -gt 0 ]]; then
      mode=in-range
    else
      mode=nearest
    fi
    if [[ -n "$count" ]]; then
      # Fill up with the entries outside the range, nearest to the baseline first.
      for d in 0 1; do
        for e in "${left[@]}"; do
          in_range "$e" && continue
          [[ "$(distance "$e")" == "$d" ]] || continue
          out+=("$e")
        done
      done
    elif [[ "$mode" == "nearest" ]]; then
      for d in 0 1; do
        for e in "${left[@]}"; do
          [[ "$(distance "$e")" == "$d" ]] && out+=("$e")
        done
        [[ ${#out[@]} -eq 0 ]] || break
      done
    fi
  fi

  printf 'strength-range: mode=%s\n' "$mode" >&2
  i=0
  for e in "${out[@]}"; do
    if [[ -n "$count" && $i -ge $count ]]; then break; fi
    printf '%s\n' "$e"
    i=$((i + 1))
  done
}

cmd="${1:-}"
[[ $# -gt 0 ]] && shift
case "$cmd" in
  filter) cmd_filter "$@" ;;
  -h | --help) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac
