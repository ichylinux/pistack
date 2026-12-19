#!/usr/bin/env bash
# Move the recorded session start date of an existing RETRO to the real start
# date of its session, once the files an older new-retro-file.sh did not distill
# have been distilled.
#
#   fix-retro-start-date.sh [--distilled] <session file>
#
# <session file> is YYYY-MM-DD-<slug>-<NNN>-SPEC.md or -REVIEW.md (-ASK.md only
# when the slug has no SPEC and no REVIEW). It only names the slug and the
# sessions directory (<...>/.pistack/sessions). The RETROs are the
# `*-RETRO.md` of that slug in the `retrospecives` directory next to it.
#
# S is the earliest filename date of the SPEC / REVIEW files that exist for the
# slug (an ASK-only slug: the earliest ASK date). E is the latest SPEC / REVIEW
# date (ASK-only: the latest ASK date). A RETRO is shifted when it records a
# start date d with S < d <= E (`sessions` values; without `sessions`, the
# `session_id`; without that, `session_date`). Those dates are moved to S.
#
# Decision order (the first that applies; the RETRO is unchanged unless noted):
#   1. bad path / symlink / not under .pistack/sessions: exit 1
#   2. no RETRO of the slug: exit 1
#   3. a RETRO already records S: prints its path, `ok (matches)`, exit 0
#   4. no RETRO records a date to move: exit 1
#   5. two or more RETROs record a date to move: exit 1 (merge them with
#      ichy-retrospective first)
#   6. one RETRO is shifted. It needs `date:` in its frontmatter (exit 1)
#   7. without --distilled: prints the path on stdout, `undistilled:` and
#      `next-decision:` on stderr, exit 3. The files dated up to the RETRO's
#      upper bound that an older version did not distill are counted.
#   8. with --distilled (the caller states that those files are distilled into
#      the RETRO): `session_date`, `session_id`, `sessions`, the file name, and
#      the start dates under `## 対象セッション` are rewritten line by line;
#      every other byte stays. Prints the new path, `fix: ...` on stderr, exit 0.
# Exit codes: 0 rewritten / already matches, 1 refused or failed, 2 usage,
# 3 waiting for distillation. Session files are only read. git is not called.
# The RETRO is written to a temporary file next to it and moved (mode 600).
set -euo pipefail

usage() {
  cat >&2 <<'EOF2'
Move the recorded session start date of a RETRO to the real session start.

  fix-retro-start-date.sh [--distilled] <session file>

  <session file>  YYYY-MM-DD-<slug>-<NNN>-SPEC.md or -REVIEW.md
                  (or -ASK.md when the slug has no SPEC and no REVIEW),
                  under <...>/.pistack/sessions
  --distilled     the files that the old RETRO did not distill are now
                  distilled into it; without it the RETRO is not changed and
                  the command exits 3 after printing `undistilled:` and
                  `next-decision:` on stderr

The session starts on the earliest SPEC / REVIEW date of the slug. A RETRO that
records a start date later than that (up to the latest SPEC / REVIEW date) has
that date moved: session_date, session_id, sessions, the file name, and the
start dates in `## 対象セッション` are rewritten. Exit codes: 0 rewritten or
already matches, 1 refused, 2 usage, 3 waiting for distillation (RETRO unchanged).
EOF2
}

distilled=0
target=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --distilled)
      distilled=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --*)
      echo "fix-retro-start-date: unknown option: $1" >&2
      usage
      exit 2
      ;;
    *)
      if [[ -n "$target" ]]; then
        echo "fix-retro-start-date: unexpected argument: $1" >&2
        exit 2
      fi
      target="$1"
      shift
      ;;
  esac
done
[[ -n "$target" ]] || { usage; exit 2; }

[[ -f "$target" ]] || {
  echo "fix-retro-start-date: not found: $target" >&2
  exit 1
}
base="${target##*/}"
[[ "$base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || {
  echo "fix-retro-start-date: not a session name: $target (expected YYYY-MM-DD-<slug>-<NNN>-SPEC.md, -REVIEW.md, or -ASK.md)" >&2
  exit 1
}
slug="${BASH_REMATCH[2]}"
target_kind="${BASH_REMATCH[4]}"

session_dir="$(cd "$(dirname "$target")" && pwd)"
session_dir_phys="$(cd "$(dirname "$target")" && pwd -P)"
session_parent="$(dirname "$session_dir")"
session_parent_phys="$(dirname "$session_dir_phys")"
[[ -L "$session_parent" ]] && {
  echo "fix-retro-start-date: refusing symlink: $session_parent" >&2
  exit 1
}
[[ -L "$session_dir" ]] && {
  echo "fix-retro-start-date: refusing symlink: $session_dir" >&2
  exit 1
}
if [[ "${session_dir##*/}" != "sessions" || "${session_parent##*/}" != ".pistack" ||
  "${session_dir_phys##*/}" != "sessions" || "${session_parent_phys##*/}" != ".pistack" ]]; then
  echo "fix-retro-start-date: not under .pistack/sessions: $target" >&2
  exit 1
fi

catalog=""
shopt -s nullglob
for f in "$session_dir"/*-SPEC.md "$session_dir"/*-REVIEW.md "$session_dir"/*-ASK.md; do
  b="${f##*/}"
  [[ "$b" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || continue
  [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
  catalog="$catalog${BASH_REMATCH[1]}"$'\t'"$((10#${BASH_REMATCH[3]}))"$'\t'"${BASH_REMATCH[4]}"$'\t'"$f"$'\n'
done
shopt -u nullglob

# S / E / 開始 NNN。
ask_only=0
s_date=""
e_date=""
while IFS=$'\t' read -r d n kind path; do
  [[ -n "$d" ]] || continue
  [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || continue
  if [[ -z "$s_date" || "$d" < "$s_date" ]]; then s_date="$d"; fi
  if [[ -z "$e_date" || "$d" > "$e_date" ]]; then e_date="$d"; fi
done <<<"$catalog"
if [[ -z "$s_date" ]]; then
  ask_only=1
  while IFS=$'\t' read -r d n kind path; do
    [[ -n "$d" ]] || continue
    [[ "$kind" == "ASK" ]] || continue
    if [[ -z "$s_date" || "$d" < "$s_date" ]]; then s_date="$d"; fi
    if [[ -z "$e_date" || "$d" > "$e_date" ]]; then e_date="$d"; fi
  done <<<"$catalog"
  if [[ "$target_kind" != "ASK" ]]; then
    echo "fix-retro-start-date: no session file found for slug: $slug in $session_dir" >&2
    exit 1
  fi
fi
if [[ "$target_kind" == "ASK" && "$ask_only" -eq 0 ]]; then
  echo "fix-retro-start-date: an ASK does not start a session when SPEC or REVIEW exists: $target" >&2
  exit 1
fi
s_nnn=""
while IFS=$'\t' read -r d n kind path; do
  [[ -n "$d" && "$d" == "$s_date" ]] || continue
  if [[ "$ask_only" -eq 1 ]]; then
    [[ "$kind" == "ASK" ]] || continue
  else
    [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || continue
  fi
  if [[ -z "$s_nnn" ]] || ((n < s_nnn)); then s_nnn="$n"; fi
done <<<"$catalog"
s_id="$slug/$s_date/$s_nnn"

retro_dir="$session_parent/retrospecives"
[[ -L "$retro_dir" ]] && {
  echo "fix-retro-start-date: refusing symlink: $retro_dir" >&2
  exit 1
}
cands=()
if [[ -d "$retro_dir" ]]; then
  shopt -s nullglob
  for cand in "$retro_dir"/*-RETRO.md; do
    b="${cand##*/}"
    [[ "$b" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-RETRO\.md$ ]] || continue
    [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
    if [[ -L "$cand" ]]; then
      echo "fix-retro-start-date: refusing symlink: $cand" >&2
      exit 1
    fi
    [[ -f "$cand" ]] || continue
    cands+=("$cand")
  done
  shopt -u nullglob
fi
if ((${#cands[@]} == 0)); then
  echo "no RETRO for slug: $slug; run new-retro-file.sh first" >&2
  exit 1
fi

fm_field() { # <retro> <sessions|field>
  awk -v key="$2" '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    !fm { next }
    key == "sessions" && index($0, key ":") == 1 && $0 ~ /^[a-z_]+:[[:space:]]*\r?$/ { in_list = 1; next }
    in_list && /^[[:space:]]+-[[:space:]]*/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[[:space:]]+-[[:space:]]*/, "", line)
      print line
      next
    }
    in_list { exit }
    index($0, key ":") == 1 {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[^:]*:[[:space:]]*/, "", line)
      print line
      exit
    }
  ' "$1" | sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g' -e 's/\\\\/\\/g'
}

# 記録済みの開始日（1行1つ、昇順・重複なし）。sessions、無ければ session_id、無ければ session_date。
recorded_dates() { # <retro>
  local vals v rest
  vals="$(fm_field "$1" sessions | sed '/^$/d')"
  [[ -n "$vals" ]] || vals="$(fm_field "$1" session_id | sed -n '1p')"
  if [[ -z "$vals" ]]; then
    v="$(fm_field "$1" session_date | sed -n '1p')"
    [[ "$v" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && printf '%s\n' "$v"
    return 0
  fi
  while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    rest="${v%/*}"
    [[ "$rest" != "$v" ]] || continue
    rest="${rest##*/}"
    [[ "$rest" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && printf '%s\n' "$rest"
  done <<<"$vals" | LC_ALL=C sort -u
}

next_decision() { # <retro>
  awk '
    BEGIN { max = 0; region = "" }
    {
      sub(/\r$/, "")
      if (region == "comment") { if ($0 ~ /-->/) region = ""; next }
      if (region == "fence") { if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) region = ""; next }
      if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) { region = "fence"; next }
      if ($0 ~ /<!--/) { if ($0 !~ /-->/) region = "comment"; next }
      if ($0 ~ /^## /) { in_dec = ($0 ~ /^## 決定と理由[ \t]*$/); next }
      if (in_dec && $0 ~ /^### D-[0-9]+/) {
        if ($0 ~ /^### D-[0-9]+[ \t]+<決定の一行>[ \t]*$/) next
        n = $0
        sub(/^### D-/, "", n)
        sub(/[^0-9].*$/, "", n)
        if (n + 0 > max) max = n + 0
      }
    }
    END { printf "D-%03d\n", max + 1 }
  ' "$1"
}

# 3. S を記録した候補があれば、何もしない。
matches=""
moved_cands=()
all_recorded=""
bound=""
for c in "${cands[@]}"; do
  rec="$(recorded_dates "$c")"
  all_recorded="$all_recorded$rec"$'\n'
  cd_date="$(fm_field "$c" date | sed -n '1p')"
  if [[ "$cd_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    if [[ -z "$bound" || "$cd_date" > "$bound" ]]; then bound="$cd_date"; fi
  fi
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    if [[ -z "$bound" || "$d" > "$bound" ]]; then bound="$d"; fi
    if [[ "$d" == "$s_date" && -z "$matches" ]]; then matches="$c"; fi
  done <<<"$rec"
done
if [[ -n "$matches" ]]; then
  printf '%s\n' "$matches"
  printf 'ok (matches): %s\n' "$matches" >&2
  exit 0
fi

all_recorded="$(printf '%s' "$all_recorded" | sed '/^$/d' | LC_ALL=C sort -u)"

# ずれている候補と、動かす日付。
move_by=()
for c in "${cands[@]}"; do
  mv_dates=""
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    if [[ "$d" > "$s_date" && ! "$d" > "$e_date" ]]; then
      mv_dates="$mv_dates$d"$'\n'
    fi
  done <<<"$(recorded_dates "$c")"
  if [[ -n "$mv_dates" ]]; then
    moved_cands+=("$c")
    move_by+=("$(printf '%s' "$mv_dates" | sed '/^$/d' | LC_ALL=C sort -u)")
  fi
done
if ((${#moved_cands[@]} == 0)); then
  echo "no recorded start date to move (session=$s_date); run new-retro-file.sh for a new session" >&2
  exit 1
fi

# 旧版の規則での未蒸留ファイル。
undistilled_report() { # sets undist_n / undist_dates
  local spec_dates="" review_dates="" starts="" rd d n kind path st sd
  undist_n=0
  undist_dates=""
  if ((ask_only == 1)); then
    starts="$s_date"
  else
    while IFS=$'\t' read -r d n kind path; do
      [[ -n "$d" ]] || continue
      case "$kind" in
        SPEC) spec_dates="$spec_dates$d"$'\n' ;;
        REVIEW) review_dates="$review_dates$d"$'\n' ;;
      esac
    done <<<"$catalog"
    spec_dates="$(printf '%s' "$spec_dates" | sed '/^$/d' | LC_ALL=C sort -u)"
    review_dates="$(printf '%s' "$review_dates" | sed '/^$/d' | LC_ALL=C sort -u)"
    starts="$spec_dates"$'\n'
    while IFS= read -r rd; do
      [[ -n "$rd" ]] || continue
      if [[ -z "$(printf '%s\n' "$spec_dates" | awk -v d="$rd" 'NF && $0 <= d { print; exit }')" ]]; then
        starts="$starts$rd"$'\n'
      fi
    done <<<"$review_dates"
    starts="$(printf '%s' "$starts" | sed '/^$/d' | LC_ALL=C sort -u)"
  fi
  while IFS=$'\t' read -r d n kind path; do
    [[ -n "$d" ]] || continue
    [[ -z "$bound" || ! "$d" > "$bound" ]] || continue
    st=""
    while IFS= read -r sd; do
      [[ -n "$sd" ]] || continue
      if [[ ! "$sd" > "$d" ]]; then st="$sd"; fi
    done <<<"$starts"
    [[ -n "$st" ]] || st="$(printf '%s\n' "$starts" | sed -n '1p')"
    if ! printf '%s\n' "$all_recorded" | grep -qxF -- "$st"; then
      undist_n=$((undist_n + 1))
      undist_dates="$undist_dates$d"$'\n'
    fi
  done <<<"$catalog"
  undist_dates="$(printf '%s' "$undist_dates" | sed '/^$/d' | LC_ALL=C sort -u | paste -sd, -)"
}
undistilled_report
undist_line="undistilled: $slug: $undist_n file(s) dated $undist_dates are not distilled in the RETRO; distill them, then rerun with --distilled"

if ((${#moved_cands[@]} > 1)); then
  printf '%s\n' "$undist_line" >&2
  echo "multiple RETROs record a moved start date for slug: $slug; run ichy-retrospective to merge them" >&2
  exit 1
fi

retro="${moved_cands[0]}"
move_dates="${move_by[0]}"
retro_date="$(fm_field "$retro" date | sed -n '1p')"
[[ "$retro_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
  echo "no date in RETRO frontmatter: $retro; add its creation date as date: first" >&2
  exit 1
}

if ((distilled == 0)); then
  printf '%s\n' "$retro"
  printf '%s\n' "$undist_line" >&2
  printf 'next-decision: %s\n' "$(next_decision "$retro")" >&2
  exit 3
fi

tmp=""
cleanup_tmp() { [[ -z "$tmp" ]] || rm -f -- "$tmp"; }
trap cleanup_tmp EXIT
tmp="$(mktemp "$retro_dir/.fix.XXXXXX")"

FIX_MOVE="$move_dates" FIX_S="$s_date" FIX_ID="$s_id" awk '
  function lineeol(l) { return (l ~ /\r$/) ? "\r" : "" }
  function strip(l) { sub(/\r$/, "", l); return l }
  function idval(l,    v) {
    v = strip(l)
    sub(/^[ \t]+-[ \t]*/, "", v)
    sub(/[ \t]+$/, "", v)
    sub(/^"/, "", v); sub(/"$/, "", v)
    return v
  }
  function iddate(v,    r) {
    r = v
    if (!sub(/\/[^\/]*$/, "", r)) return ""
    sub(/^.*\//, "", r)
    return r
  }
  { raw[NR] = $0 }
  END {
    n = NR
    split(ENVIRON["FIX_MOVE"], mv, "\n")
    for (k in mv) if (mv[k] != "") move[mv[k]] = 1
    S = ENVIRON["FIX_S"]; SID = ENVIRON["FIX_ID"]
    fe = 0
    for (i = 2; i <= n; i++) if (strip(raw[i]) == "---") { fe = i; break }
    # フロントマター: sessions の有無と、新しい一覧
    has_sessions = 0; has_sid = 0; has_sdate = 0
    cnt = 0
    for (i = 2; i < fe; i++) {
      t = strip(raw[i])
      if (t ~ /^sessions:[ \t]*$/) {
        has_sessions = 1
        for (j = i + 1; j < fe && strip(raw[j]) ~ /^[ \t]+-/; j++) {
          v = idval(raw[j]); d = iddate(v)
          if (d in move) {
            if (!placed) { cnt++; nl[cnt] = SID; placed = 1 }
          } else { cnt++; nl[cnt] = v }
        }
        break
      }
    }
    if (!has_sessions) { cnt = 1; nl[1] = SID }
    mind = ""; minid = ""
    for (k = 1; k <= cnt; k++) {
      d = iddate(nl[k])
      if (mind == "" || d < mind) { mind = d; minid = nl[k] }
    }
    i = 2
    out_n = 0
    for (k = 1; k <= fe - 1; k++) { }
    ol = 0
    o[++ol] = raw[1]
    i = 2
    while (i < fe) {
      t = strip(raw[i]); e = lineeol(raw[i])
      if (t ~ /^session_date:/) {
        match(t, /^session_date:[ \t]*/)
        o[++ol] = substr(t, 1, RLENGTH) mind e
        if (!seen_sid_key_later(fe)) {
          o[++ol] = "session_id: \"" minid "\"" e
          if (!has_sessions) {
            o[++ol] = "sessions:" e
            o[++ol] = "  - \"" SID "\"" e
          }
        }
        i++; continue
      }
      if (t ~ /^session_id:/) {
        o[++ol] = "session_id: \"" minid "\"" e
        if (!has_sessions) {
          o[++ol] = "sessions:" e
          o[++ol] = "  - \"" SID "\"" e
        }
        i++; continue
      }
      if (t ~ /^sessions:[ \t]*$/) {
        o[++ol] = raw[i]
        i++
        placed = 0
        while (i < fe && strip(raw[i]) ~ /^[ \t]+-/) {
          v = idval(raw[i]); d = iddate(v)
          if (d in move) {
            if (!placed) { o[++ol] = "  - \"" SID "\"" lineeol(raw[i]); placed = 1 }
          } else o[++ol] = raw[i]
          i++
        }
        continue
      }
      o[++ol] = raw[i]
      i++
    }
    # 本文
    sec = ""; fence = ""
    for (i = fe; i <= n; i++) {
      line = raw[i]
      if (i == fe) { o[++ol] = line; continue }
      t = strip(line)
      if (fence != "") {
        if (match(t, /^[ \t]*(```+|~~~+)[ \t]*$/)) {
          r = t; gsub(/[ \t]/, "", r)
          if (substr(r, 1, 1) == substr(fence, 1, 1) && length(r) >= length(fence)) fence = ""
        }
        o[++ol] = line; continue
      }
      if (match(t, /^[ \t]*(```+|~~~+)/)) {
        fence = substr(t, RSTART, RLENGTH); gsub(/[ \t]/, "", fence)
        o[++ol] = line; continue
      }
      if (t ~ /^## /) { sec = t; split("", seenk); o[++ol] = line; continue }
      if (sec == "## 対象セッション" && t ~ /^- (セッション開始日|追記したセッションの開始日):[ \t]*[0-9]{4}-[0-9]{2}-[0-9]{2}/) {
        match(t, /[0-9]{4}-[0-9]{2}-[0-9]{2}/)
        d = substr(t, RSTART, RLENGTH)
        if (d in move) {
          line = substr(line, 1, RSTART - 1) S substr(line, RSTART + RLENGTH)
          if (S in seenk) continue
          seenk[S] = 1
        } else seenk[d] = 1
      }
      o[++ol] = line
    }
    for (k = 1; k <= ol; k++) print o[k]
  }
  function seen_sid_key_later(fe,    q) {
    for (q = 2; q < fe; q++) if (strip(raw[q]) ~ /^session_id:/) return 1
    return 0
  }
' "$retro" >"$tmp"

# 元のファイルが改行で終わらないときは、最後の改行も揃える。
if [[ -n "$(tail -c1 "$retro")" ]]; then
  truncate -s -1 "$tmp"
fi

new_date="$(fm_field "$tmp" session_date | sed -n '1p')"
[[ "$new_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
  echo "fix-retro-start-date: could not rewrite session_date in: $retro" >&2
  exit 1
}
dest="$retro_dir/$new_date-$slug-RETRO.md"
if [[ "$dest" != "$retro" && ( -e "$dest" || -L "$dest" ) ]]; then
  echo "refusing to overwrite: $dest" >&2
  exit 1
fi
chmod 600 "$tmp"
mv -f -- "$tmp" "$dest"
tmp=""
if [[ "$dest" != "$retro" ]]; then
  rm -f -- "$retro"
fi
printf '%s\n' "$dest"
printf 'fix: %s: %s -> %s: %s\n' "$slug" "$(printf '%s' "$move_dates" | paste -sd, -)" "$s_date" "$dest" >&2
