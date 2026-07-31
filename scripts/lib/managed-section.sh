#!/bin/sh

codex_env_managed_section_begin_marker() {
  printf '<!-- %s:managed-section-v1 BEGIN -->\n' "$1"
}

codex_env_managed_section_end_marker() {
  printf '<!-- %s:managed-section-v1 END -->\n' "$1"
}

codex_env_managed_section_state() {
  codex_env_section_file=$1
  codex_env_section_marker_id=$2
  codex_env_section_begin=$(codex_env_managed_section_begin_marker \
    "$codex_env_section_marker_id")
  codex_env_section_end=$(codex_env_managed_section_end_marker \
    "$codex_env_section_marker_id")

  awk \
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
