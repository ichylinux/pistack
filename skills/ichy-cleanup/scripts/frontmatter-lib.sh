# YAML front matter helpers shared by the scripts of every skill. Sourced, not executed.
# Bash 3.2. No state, no other library.

# A value for a double-quoted YAML scalar. Newline, CR, and tab become a space.
yaml_escape() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# Undoes yaml_escape and the surrounding quotes, line by line.
fm_unquote() {
  sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g' -e 's/\\\\/\\/g'
}

# Drops trailing spaces and tabs, line by line.
fm_rtrim() {
  awk '{ sub(/[ \t]+$/, ""); print }'
}

# Raw values of a front matter key, one per line, still quoted.
#   field: the text after the first "<key>:"
#   list:  the items under a bare "<key>:"; a value on the key line is skipped
#   any:   the items under a bare "<key>:", or the text on the key line
fm_read() { # <file> <key> <field|list|any>
  awk -v key="$2" -v mode="$3" '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    !fm { next }
    { line = $0; sub(/\r$/, "", line) }
    in_list && line ~ /^[ \t]+-/ { sub(/^[ \t]+-[ \t]*/, "", line); print line; next }
    in_list { exit }
    index(line, key ":") != 1 { next }
    { sub(/^[^:]*:[ \t]*/, "", line) }
    mode != "field" && line == "" { in_list = 1; next }
    mode == "list" { next }
    { print line; exit }
  ' "$1"
}
