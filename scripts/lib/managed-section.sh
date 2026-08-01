#!/bin/sh

codex_env_managed_section_marker_id_is_valid() {
  codex_env_section_marker_candidate=$1
  case "$codex_env_section_marker_candidate" in
    [a-z0-9]*)
      ;;
    *)
      return 1
      ;;
  esac
  case "$codex_env_section_marker_candidate" in
    *[!a-z0-9:-]*)
      return 1
      ;;
  esac
}

codex_env_managed_section_begin_marker() {
  printf '<!-- %s:managed-section-v1 BEGIN -->\n' "$1"
}

codex_env_managed_section_end_marker() {
  printf '<!-- %s:managed-section-v1 END -->\n' "$1"
}

codex_env_managed_section_state() {
  codex_env_section_file=$1
  codex_env_section_marker_id=$2
  codex_env_managed_section_marker_id_is_valid \
    "$codex_env_section_marker_id" || return 1
  [ -f "$codex_env_section_file" ] || return 1
  [ ! -L "$codex_env_section_file" ] || return 1
  [ -r "$codex_env_section_file" ] || return 1
  codex_env_section_begin=$(codex_env_managed_section_begin_marker \
    "$codex_env_section_marker_id")
  codex_env_section_end=$(codex_env_managed_section_end_marker \
    "$codex_env_section_marker_id")

  LC_ALL=C awk \
    -v begin="$codex_env_section_begin" \
    -v end="$codex_env_section_end" '
      BEGIN {
        begin_count = 0
        end_count = 0
        open = 0
        nested = 0
        reversed = 0
      }
      $0 == begin {
        begin_count++
        if (open) {
          nested = 1
        }
        open = 1
        next
      }
      $0 == end {
        end_count++
        if (!open) {
          reversed = 1
        } else {
          open = 0
        }
        next
      }
      END {
        if (begin_count == 0 && end_count == 0) {
          print "absent"
        } else if (begin_count == 0) {
          print "missing-begin"
        } else if (end_count == 0) {
          print "missing-end"
        } else if (nested) {
          print "nested"
        } else if (begin_count > 1 || end_count > 1) {
          print "duplicate"
        } else if (reversed) {
          print "reversed"
        } else {
          print "valid"
        }
      }
    ' "$codex_env_section_file"
}

codex_env_managed_section_is_lf_text() {
  codex_env_section_text_file=$1
  codex_env_section_text_allow_empty=$2
  [ -f "$codex_env_section_text_file" ] || return 1
  [ ! -L "$codex_env_section_text_file" ] || return 1
  [ -r "$codex_env_section_text_file" ] || return 1

  codex_env_section_text_size=$(wc -c <"$codex_env_section_text_file" |
    tr -d ' ') || return 1
  codex_env_section_without_nul=$(LC_ALL=C tr -d '\000' \
    <"$codex_env_section_text_file" | wc -c | tr -d ' ') || return 1
  [ "$codex_env_section_text_size" = "$codex_env_section_without_nul" ] ||
    return 1
  codex_env_section_without_cr=$(LC_ALL=C tr -d '\r' \
    <"$codex_env_section_text_file" | wc -c | tr -d ' ') || return 1
  [ "$codex_env_section_text_size" = "$codex_env_section_without_cr" ] ||
    return 1

  if [ "$codex_env_section_text_size" -eq 0 ]; then
    [ "$codex_env_section_text_allow_empty" = true ]
    return
  fi

  codex_env_section_text_last=$(
    tail -c 1 "$codex_env_section_text_file" && printf x
  ) || return 1
  [ "$codex_env_section_text_last" = "$(printf '\nx')" ]
}

codex_env_managed_section_files_are_distinct() {
  [ "$1" != "$2" ] || return 1
  if [ "$1" -ef "$2" ] 2>/dev/null; then
    return 1
  fi
}

codex_env_managed_section_extract() {
  codex_env_section_extract_target=$1
  codex_env_section_extract_marker_id=$2
  codex_env_section_extract_output=$3

  codex_env_managed_section_marker_id_is_valid \
    "$codex_env_section_extract_marker_id" || return 1
  [ -f "$codex_env_section_extract_output" ] || return 1
  [ ! -L "$codex_env_section_extract_output" ] || return 1
  [ -w "$codex_env_section_extract_output" ] || return 1
  codex_env_managed_section_files_are_distinct \
    "$codex_env_section_extract_target" \
    "$codex_env_section_extract_output" || return 1
  codex_env_managed_section_is_lf_text \
    "$codex_env_section_extract_target" false || return 1
  codex_env_section_extract_state=$(codex_env_managed_section_state \
    "$codex_env_section_extract_target" \
    "$codex_env_section_extract_marker_id") || return 1
  [ "$codex_env_section_extract_state" = valid ] || return 1

  codex_env_section_extract_begin=$(codex_env_managed_section_begin_marker \
    "$codex_env_section_extract_marker_id")
  codex_env_section_extract_end=$(codex_env_managed_section_end_marker \
    "$codex_env_section_extract_marker_id")
  : >"$codex_env_section_extract_output"
  LC_ALL=C awk \
    -v begin="$codex_env_section_extract_begin" \
    -v end="$codex_env_section_extract_end" '
      $0 == begin {
        inside = 1
        next
      }
      $0 == end {
        exit
      }
      inside {
        print
      }
    ' "$codex_env_section_extract_target" \
    >"$codex_env_section_extract_output"
}

codex_env_managed_section_render() {
  codex_env_section_render_target=$1
  codex_env_section_render_marker_id=$2
  codex_env_section_render_desired=$3
  codex_env_section_render_output=$4

  codex_env_managed_section_marker_id_is_valid \
    "$codex_env_section_render_marker_id" || return 1
  [ -f "$codex_env_section_render_output" ] || return 1
  [ ! -L "$codex_env_section_render_output" ] || return 1
  [ -w "$codex_env_section_render_output" ] || return 1
  codex_env_managed_section_files_are_distinct \
    "$codex_env_section_render_target" \
    "$codex_env_section_render_desired" || return 1
  codex_env_managed_section_files_are_distinct \
    "$codex_env_section_render_target" \
    "$codex_env_section_render_output" || return 1
  codex_env_managed_section_files_are_distinct \
    "$codex_env_section_render_desired" \
    "$codex_env_section_render_output" || return 1
  codex_env_managed_section_is_lf_text \
    "$codex_env_section_render_target" false || return 1
  codex_env_managed_section_is_lf_text \
    "$codex_env_section_render_desired" true || return 1
  codex_env_section_render_state=$(codex_env_managed_section_state \
    "$codex_env_section_render_target" \
    "$codex_env_section_render_marker_id") || return 1
  [ "$codex_env_section_render_state" = valid ] || return 1

  codex_env_section_render_begin=$(codex_env_managed_section_begin_marker \
    "$codex_env_section_render_marker_id")
  codex_env_section_render_end=$(codex_env_managed_section_end_marker \
    "$codex_env_section_render_marker_id")
  : >"$codex_env_section_render_output"
  {
    LC_ALL=C awk \
      -v begin="$codex_env_section_render_begin" '
        {
          print
        }
        $0 == begin {
          exit
        }
      ' "$codex_env_section_render_target"
    cat "$codex_env_section_render_desired"
    LC_ALL=C awk \
      -v end="$codex_env_section_render_end" '
        $0 == end {
          after = 1
        }
        after {
          print
        }
      ' "$codex_env_section_render_target"
  } >"$codex_env_section_render_output" || return 1

  codex_env_managed_section_is_lf_text \
    "$codex_env_section_render_output" false || return 1
  codex_env_section_render_output_state=$(codex_env_managed_section_state \
    "$codex_env_section_render_output" \
    "$codex_env_section_render_marker_id") || return 1
  [ "$codex_env_section_render_output_state" = valid ]
}
