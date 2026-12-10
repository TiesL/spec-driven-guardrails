#!/usr/bin/env bash
# S1060, S1061 — the adoption-registry skill names no legacy Dutch label, and every label it tells the adopter to look for resolves in the adopter's files, computed at run time (#1000 AC1, AC3; A91 addendum 2 D1 item 2).
# Covers: F6, F3
#
# Defect (#1000, finding walk-n-a-registry-dutch-labels): skills/adoption-registry/SKILL.md
# sends the adopter to `Standaard` (`ja`/`vraag`), "Van toepassing als", "Ja betekent" and
# "Niet-functionele kenmerken". The adopter's CHANGES.md carries Default (yes/question),
# Applies if and Yes means, and templates/PRD.md carries the heading "Non-functional
# characteristics". The label migration never reached the skill.
#
# Seam: the skill's text and the two adopter files, nothing else. A91 addendum 2 D1 item 2
# (refute lexically) is the whole of what this case does with prose:
#   S1060  the legacy deny list: six named spellings, searched in the whole skill text. A
#          hit refutes. It is a named set on purpose: the archive spells them differently
#          ("Ja betekende"), so a set computed from CHANGES-ARCHIEF.md would miss. The bare
#          word ja is not on it: pre-migration adopters still carry ja rows, and the
#          readers of those rows (adopt.sh, pending-changes.sh) must keep reading them.
#   S1061  the resolve rule: a table of recorded label units. A unit is a label-free anchor
#          excerpt of the skill plus the delimiters of one slot in it. The token found in
#          the slot must be a member of a set computed from the adopter's files:
#            field names     the `- **X:**` fields of the entries of CHANGES.md
#            Default values  the values of its `**Default:**` fields
#            sections        the `## ` headings of templates/PRD.md
#          The rule reads no recorded list of the adopter's labels and the table holds no
#          label, so a label the adopter's files do not carry is red whatever its
#          spelling. (The English labels the case does hold, the R9 mapping in fixed_form
#          and the texts the arms inject, only build the mutation base and its mutants;
#          neither rule ever reads them.)
#          A unit whose anchor, slot or right-hand context is gone is `unit-missing`:
#          never "nothing to check" (A91 addendum 2 D2, the pin-missing precedent).
# The text is whitespace-normalised first, so a line wrap in a label or in an anchor
# changes nothing.
#
# This case proves "not there" and "resolves". It never proves that a sentence is right:
# a wrong label at a place that is not a recorded unit passes S1061, and a wrong label
# that is not one of the six spellings passes S1060. Judging new skill prose stays with
# the Reviewer (A97). It does not touch check-no-dutch.sh, and it scans no other file.
#
# Mutation arms (each shown to apply: the text changed and holds the injected literal).
# They run on the form the maintainer's R9 mapping gives the skill, not on the live
# skill, so they run (and are red or green for their own reason) whether the live skill
# is the pre-fix text or the fixed one:
#   S1060  one Dutch label put back, six arms; a bare ja left in place is green.
#   S1061  per unit: a plausible wrong label (not on the deny list) is red as
#          label-not-in-adopter-files while S1060 stays green, and a deleted anchor is
#          red as unit-missing; per adopter file: a renamed field, a renamed Default
#          value, a renamed PRD heading and a missing file are red, which proves the set
#          is computed from the files and not copied here.
#
# Red before green: red at 1820c87 (the live skill is the pre-fix text): S1060 names all
# six spellings, S1061 names every pre-fix label at its unit. Green once the eight
# places of the R9 mapping are replaced.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

# Byte-wise string handling: every match is literal, and in a multibyte locale bash needs
# seconds for the slot reads of the arms.
export LC_ALL=C

skill_rel="skills/adoption-registry/SKILL.md"
skill_file="$TEST_REPO_ROOT/$skill_rel"
[ -f "$skill_file" ] || { fail "S1060 — $skill_rel is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

NL=$'\n'

# ---------------------------------------------------------------- the units
# id|kind|anchor|open|right
#   anchor  a label-free excerpt of the flattened skill that must occur exactly once
#   open    the delimiter before the token ("" means the token starts right after the anchor)
#   right   the literal after the token; the token is the text from the last <open> before
#           the first <right> after the anchor, and it must be 1 to 60 characters long
#   kind    field (a field name), value (a Default value), section (a PRD heading) or
#           pair (`Field: value`)
# The ids name the line of the skill at 1820c87 where the unit sits.
units() {
  cat <<'UNITS'
u22-field-default|field|closed question, a `||`
u22-value-first|value|closed question, a |`|`/`
u22-value-second|value|closed question, a |`|`), a
u22-field-applies-if|field|closed question, a |"|" condition, and what
u23-value-answer|value|condition, and what |`|` concretely means
u26-pair-first|pair|watch for this during review. |`|` vs.
u26-pair-second|pair|watch for this during review. |`|` only determines the starting point
u28-pair|pair|`adopt.sh` sets every currently applicable |`|` change to
u30-pair|pair|(a provisional stamp, not a decision); |`|` changes are never answered automatically
u48-section|section|not only the NFRs from |"|" — `process-prd`
u55-pair|pair|An unanswered **|`|`** row
u81-field-yes-means|field|carry out what the entry describes under |"|". If that's
u91-field-yes-means|field|A `CHANGES.md` entry's |"|" clause sometimes changes
u98-field-meaning-version|field|bump the entry's |**|:**`
u110-field-applies-if|field|## When a row's "||" narrows after
u111-field-yes-means|field|The mirror image of the above: instead of |"|" getting stricter
u112-field-applies-if|field|getting stricter, an entry's |**|:**`
UNITS
}

# The six legacy spellings of AC1's grep, as a named set (not computed, see the header).
legacy_labels() {
  cat <<'LEGACY'
Standaard
Van toepassing als
Ja betekent
Niet-functionele
`ja`
`vraag`
LEGACY
}

# ---------------------------------------------------------------- text helpers
# One line, single spaces: a wrapped label or anchor reads the same.
flatten() { tr '\n\t' '  ' | tr -s ' '; }

# AFTER = the text after the first occurrence of $2 in $1 (the caller has seen it is there).
# Offsets, not "${1#*"$2"}": that pattern needs tens of milliseconds when it finds nothing.
str_after() {
  local head="${1%%"$2"*}"
  AFTER="${1:$((${#head} + ${#2}))}"
}

count_literal() {
  local rest="$1" needle="$2" n=0
  [ -n "$needle" ] || { printf '0'; return; }
  while case "$rest" in *"$needle"*) true ;; *) false ;; esac; do
    n=$((n + 1))
    str_after "$rest" "$needle"
    rest="$AFTER"
  done
  printf '%s' "$n"
}

replace_all() {
  local rest="$1" old="$2" new="$3" out=""
  while case "$rest" in *"$old"*) true ;; *) false ;; esac; do
    out="$out${rest%%"$old"*}$new"
    str_after "$rest" "$old"
    rest="$AFTER"
  done
  printf '%s%s' "$out" "$rest"
}

# TOKEN = the token in a unit's slot. Returns 1 when the unit is not there.
slot_token() {
  local text="$1" anchor="$2" open="$3" right="$4" before
  TOKEN=""
  [ "$(count_literal "$text" "$anchor")" -eq 1 ] || return 1
  str_after "$text" "$anchor"
  case "$AFTER" in *"$right"*) ;; *) return 1 ;; esac
  before="${AFTER%%"$right"*}"
  if [ -n "$open" ]; then
    case "$before" in *"$open"*) ;; *) return 1 ;; esac
    before="${before##*"$open"}"
  fi
  [ -n "$before" ] && [ "${#before}" -le 60 ] || return 1
  TOKEN="$before"
}

# MUTATED = the text with one unit's token replaced. Returns 1 when the unit is not there.
slot_replace() {
  local text="$1" anchor="$2" open="$3" right="$4" new="$5" rest before
  slot_token "$text" "$anchor" "$open" "$right" || return 1
  str_after "$text" "$anchor"
  rest="$AFTER"
  before="${rest%%"$right"*}"
  MUTATED="${text%%"$anchor"*}$anchor${before%"$TOKEN"}$new${rest:${#before}}"
}

# ---------------------------------------------------------------- the adopter's sets
# FIELDS, DEFAULTS and SECTIONS: newline-delimited, with a newline at both ends, so a
# member test is a glob on "<newline>x<newline>".
member() {
  [ -n "$2" ] || return 1
  case "$1" in *"$NL$2$NL"*) return 0 ;; esac
  return 1
}

adopter_sets() {
  local root="$1" line in_entry=0 field value heading
  local bullet='- **' close=':**' h2='## '
  FIELDS="$NL" DEFAULTS="$NL" SECTIONS="$NL"
  if [ -r "$root/CHANGES.md" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        "$h2"*) in_entry=1 ;;
        "$bullet"*"$close"*)
          [ "$in_entry" -eq 1 ] || continue
          field="${line#"$bullet"}"
          field="${field%%"$close"*}"
          member "$FIELDS" "$field" || FIELDS="$FIELDS$field$NL"
          if [ "$field" = Default ]; then
            value="$(printf '%s' "${line#*"$close"}" | tr -d '[:space:]')"
            if [ -n "$value" ] && ! member "$DEFAULTS" "$value"; then DEFAULTS="$DEFAULTS$value$NL"; fi
          fi ;;
      esac
    done < "$root/CHANGES.md"
  fi
  if [ -r "$root/templates/PRD.md" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        "$h2"*)
          heading="${line#"$h2"}"
          heading="${heading%"${heading##*[! ]}"}"
          member "$SECTIONS" "$heading" || SECTIONS="$SECTIONS$heading$NL" ;;
      esac
    done < "$root/templates/PRD.md"
  fi
}

# ---------------------------------------------------------------- the two rules
# Both print one finding per line and nothing when there is none.
deny_findings() {
  local label
  while IFS= read -r label; do
    case "$1" in *"$label"*) printf 'legacy-label %s\n' "$label" ;; esac
  done < <(legacy_labels)
}

unit_findings() {
  local text="$1" id kind anchor open right token field value
  [ "$FIELDS" != "$NL" ] || printf 'adopter-set-empty the field names of the CHANGES.md entries\n'
  [ "$DEFAULTS" != "$NL" ] || printf 'adopter-set-empty the Default values of the CHANGES.md entries\n'
  [ "$SECTIONS" != "$NL" ] || printf 'adopter-set-empty the ## headings of templates/PRD.md\n'
  while IFS='|' read -r id kind anchor open right; do
    [ -n "$id" ] || continue
    if ! slot_token "$text" "$anchor" "$open" "$right"; then
      printf 'unit-missing %s\n' "$id"
      continue
    fi
    token="$TOKEN"
    case "$kind" in
      field)
        member "$FIELDS" "$token" || printf 'label-not-in-adopter-files %s (unit %s, a field name)\n' "$token" "$id" ;;
      value)
        member "$DEFAULTS" "$token" || printf 'label-not-in-adopter-files %s (unit %s, a Default value)\n' "$token" "$id" ;;
      section)
        member "$SECTIONS" "$token" || printf 'label-not-in-adopter-files %s (unit %s, a PRD section name)\n' "$token" "$id" ;;
      pair)
        case "$token" in
          *": "*)
            field="${token%%: *}"
            value="${token#*: }"
            member "$FIELDS" "$field" || printf 'label-not-in-adopter-files %s (unit %s, the field of a "field: value" pair)\n' "$field" "$id"
            member "$DEFAULTS" "$value" || printf 'label-not-in-adopter-files %s (unit %s, the value of a "field: value" pair)\n' "$value" "$id" ;;
          *) printf 'label-not-in-adopter-files %s (unit %s, not a "field: value" pair)\n' "$token" "$id" ;;
        esac ;;
      *) printf 'unit-missing %s (unknown kind %s)\n' "$id" "$kind" ;;
    esac
  done < <(units)
}

# ---------------------------------------------------------------- arm bookkeeping
arms=0
arm_applied() { # <arm> <base text> <mutated text> <literal the arm injects, or empty>
  if [ "$2" = "$3" ]; then
    fail "$1 — the arm did not change the text, so it did not apply"
    return 1
  fi
  if [ -n "$4" ]; then
    case "$3" in
      *"$4"*) ;;
      *) fail "$1 — the arm's literal '$4' is not in the mutated text, so it did not apply"; return 1 ;;
    esac
  fi
  arms=$((arms + 1))
}
arm_expect() { # <arm> <findings> <needle>
  case "$2" in
    *"$3"*) return 0 ;;
  esac
  fail "$1 — expected a finding '$3'; got: ${2:-<none>}"
  return 1
}
arm_silent() { # <arm> <rule name> <findings>
  [ -z "$3" ] && return 0
  fail "$1 — $2 must stay green for this arm; got: $3"
  return 1
}

# ---------------------------------------------------------------- the live skill
adopter_sets "$TEST_REPO_ROOT"
live="$(flatten < "$skill_file")"

lines_of() { # the lines of the skill file that hold a literal, for the message only
  { grep -nF -e "$1" "$skill_file" || true; } | cut -d: -f1 | tr '\n' ' '
}

live_deny="$(deny_findings "$live")"
if [ -n "$live_deny" ]; then
  while IFS= read -r finding; do
    label="${finding#legacy-label }"
    fail "S1060 — $finding in $skill_rel (line(s) $(lines_of "$label")of the file)"
  done <<< "$live_deny"
fi

live_units="$(unit_findings "$live")"
if [ -n "$live_units" ]; then
  while IFS= read -r finding; do
    fail "S1061 — $finding in $skill_rel"
  done <<< "$live_units"
fi

# ---------------------------------------------------------------- the mutation base
# The R9 mapping (D2 a, comment 7580738618) applied to the live text. For a fixed skill it
# changes nothing; for the pre-fix skill it gives the fixed form. The arms below start
# here, so they do not depend on the state of the live skill. The base itself must be
# green for both rules: that also shows that the labels the maintainer chose resolve in
# the adopter's files.
fixed_form() {
  local t="$1"
  # shellcheck disable=SC2016 # literal backticks of the skill text
  {
    t="$(replace_all "$t" 'a `Standaard` (`ja`/`vraag`), a "Van toepassing als" condition, and what `ja` concretely means' 'a `Default` (`yes`/`question`), an "Applies if" condition, and what `yes` concretely means')"
    t="$(replace_all "$t" '`Standaard: ja`' '`Default: yes`')"
    t="$(replace_all "$t" '`Standaard: vraag`' '`Default: question`')"
    t="$(replace_all "$t" '"Niet-functionele kenmerken"' '"Non-functional characteristics"')"
    t="$(replace_all "$t" '"Ja betekent"' '"Yes means"')"
  }
  printf '%s' "$t"
}

base="$(fixed_form "$live")"
base_ok=1
base_deny="$(deny_findings "$base")"
base_units="$(unit_findings "$base")"
if [ -n "$base_deny" ] || [ -n "$base_units" ]; then
  base_ok=0
  fail "S1060/S1061 — the arms' base (the live skill with the R9 mapping applied) still has findings, so the mutation arms are skipped: ${base_deny:+$base_deny }${base_units:-}"
fi

if [ "$base_ok" -eq 1 ]; then

  # ------------------------------------------------------------ S1060 arms
  # shellcheck disable=SC2016 # literal backticks of the skill text
  while IFS='|' read -r label old new; do
    arm="S1060 arm legacy $label"
    case "$base" in
      *"$old"*) ;;
      *) fail "$arm — the base lacks '$old', so the arm cannot apply"; continue ;;
    esac
    str_after "$base" "$old"
    mutated="${base%%"$old"*}$new$AFTER"
    arm_applied "$arm" "$base" "$mutated" "$new" || continue
    arm_expect "$arm" "$(deny_findings "$mutated")" "legacy-label $label"
  done <<'ARMS'
Standaard|`Default: question` changes are never|`Standaard: question` changes are never
Van toepassing als|"Applies if" condition|"Van toepassing als" condition
Ja betekent|under "Yes means". If|under "Ja betekent". If
Niet-functionele|"Non-functional characteristics"|"Niet-functionele kenmerken"
`ja`|`yes` concretely means|`ja` concretely means
`vraag`|(`yes`/`question`)|(`yes`/`vraag`)
ARMS

  # The bare word is not a legacy label: the rows of pre-migration adopters still carry it.
  mutated="$base A row from before the migration may still read ja or nee."
  arm_applied "S1060 control bare ja" "$base" "$mutated" "still read ja or nee" \
    && {
      arm_silent "S1060 control bare ja" "S1060" "$(deny_findings "$mutated")"
      arm_silent "S1060 control bare ja" "S1061" "$(unit_findings "$mutated")"
    }

  # ------------------------------------------------------------ S1061 arms, per unit
  while IFS='|' read -r id kind anchor open right; do
    [ -n "$id" ] || continue
    slot_token "$base" "$anchor" "$open" "$right" || { fail "S1061 arm $id — the unit is not in the base, so its arms cannot apply"; continue; }
    token="$TOKEN"

    # a plausible wrong label, none of the six spellings: only the resolve rule goes red
    case "$kind" in
      field) variants="Applies when|Applies when" ;;
      value) variants="maybe|maybe" ;;
      section) variants="Non-functional requirements|Non-functional requirements" ;;
      pair) variants="Applies when: ${token#*: }|Applies when${NL}${token%%: *}: maybe|maybe" ;;
      *) variants="" ;;
    esac
    while IFS='|' read -r variant wrong; do
      [ -n "$variant" ] || continue
      arm="S1061 arm wrong label '$variant' at $id"
      slot_replace "$base" "$anchor" "$open" "$right" "$variant" || { fail "$arm — the slot is not in the base"; continue; }
      mutated="$MUTATED"
      arm_applied "$arm" "$base" "$mutated" "$variant" || continue
      arm_expect "$arm" "$(unit_findings "$mutated")" "label-not-in-adopter-files $wrong (unit $id,"
      arm_silent "$arm" "S1060" "$(deny_findings "$mutated")"
    done <<< "$variants"

    # the anchor deleted: the unit is missing, never "nothing to check"
    arm="S1061 arm anchor deleted at $id"
    if [ "$(count_literal "$base" "$anchor")" -ne 1 ]; then
      fail "$arm — the anchor does not occur exactly once in the base"
      continue
    fi
    str_after "$base" "$anchor"
    mutated="${base%%"$anchor"*}$AFTER"
    arm_applied "$arm" "$base" "$mutated" "" || continue
    [ "$(count_literal "$mutated" "$anchor")" -eq 0 ] || { fail "$arm — the anchor is still in the mutated text, so the arm did not apply"; continue; }
    arm_expect "$arm" "$(unit_findings "$mutated")" "unit-missing $id"
  done < <(units)

  # ------------------------------------------------------------ S1061 arms, per adopter file
  # Each arm edits a copy of one adopter file and recomputes the sets from the copy. A
  # case that held a copy of the labels would stay green in every one of them.
  make_root() { # <name> -> path of a root with copies of the two adopter files
    local r="$SANDBOX/adopter-$1"
    mkdir -p "$r/templates"
    cp "$TEST_REPO_ROOT/CHANGES.md" "$r/CHANGES.md"
    cp "$TEST_REPO_ROOT/templates/PRD.md" "$r/templates/PRD.md"
    printf '%s' "$r"
  }
  edit_file() { # <file> <sed script>: edit in place, portable
    sed -e "$2" "$1" > "$1.new" && mv "$1.new" "$1"
  }
  edit_applied() { # <arm> <original> <edited copy> <literal the edit injects>
    if cmp -s "$2" "$3"; then
      fail "$1 — the edit did not change the copy, so it did not apply"
      return 1
    fi
    if ! grep -qF -e "$4" "$3"; then
      fail "$1 — the edit's literal '$4' is not in the copy, so it did not apply"
      return 1
    fi
    arms=$((arms + 1))
  }
  adopter_arm() { # <arm> <root> <needle> [<needle>...]: the base is red for each needle on this root
    local arm="$1" root="$2" needle out
    shift 2
    adopter_sets "$root"
    out="$(unit_findings "$base")"
    for needle in "$@"; do
      arm_expect "$arm" "$out" "$needle"
    done
    arm_silent "$arm" "S1060" "$(deny_findings "$base")"
    adopter_sets "$TEST_REPO_ROOT"
  }

  root="$(make_root field)"
  edit_file "$root/CHANGES.md" 's/^- \*\*Yes means:\*\*/- **Means yes:**/'
  if edit_applied "S1061 arm adopter renames Yes means" "$TEST_REPO_ROOT/CHANGES.md" "$root/CHANGES.md" '- **Means yes:**'; then
    adopter_arm "S1061 arm adopter renames Yes means" "$root" \
      "label-not-in-adopter-files Yes means (unit u81-field-yes-means," \
      "label-not-in-adopter-files Yes means (unit u91-field-yes-means,"
  fi

  root="$(make_root applies)"
  edit_file "$root/CHANGES.md" 's/^- \*\*Applies if:\*\*/- **Applies when:**/'
  if edit_applied "S1061 arm adopter renames Applies if" "$TEST_REPO_ROOT/CHANGES.md" "$root/CHANGES.md" '- **Applies when:**'; then
    adopter_arm "S1061 arm adopter renames Applies if" "$root" \
      "label-not-in-adopter-files Applies if (unit u22-field-applies-if," \
      "label-not-in-adopter-files Applies if (unit u112-field-applies-if,"
  fi

  root="$(make_root value)"
  edit_file "$root/CHANGES.md" 's/^- \*\*Default:\*\* question/- **Default:** ask/'
  if edit_applied "S1061 arm adopter renames the Default value question" "$TEST_REPO_ROOT/CHANGES.md" "$root/CHANGES.md" '- **Default:** ask'; then
    adopter_arm "S1061 arm adopter renames the Default value question" "$root" \
      "label-not-in-adopter-files question (unit u22-value-second," \
      "label-not-in-adopter-files question (unit u30-pair, the value of a"
  fi

  root="$(make_root section)"
  edit_file "$root/templates/PRD.md" 's/^## Non-functional characteristics/## Non-functional requirements/'
  if edit_applied "S1061 arm adopter renames the PRD section" "$TEST_REPO_ROOT/templates/PRD.md" "$root/templates/PRD.md" '## Non-functional requirements'; then
    adopter_arm "S1061 arm adopter renames the PRD section" "$root" \
      "label-not-in-adopter-files Non-functional characteristics (unit u48-section,"
  fi

  root="$SANDBOX/adopter-none"
  mkdir -p "$root"
  if [ -e "$root/CHANGES.md" ] || [ -e "$root/templates/PRD.md" ]; then
    fail "S1061 arm adopter files missing — the root holds an adopter file, so the arm did not apply"
  else
    arms=$((arms + 1))
  fi
  adopter_arm "S1061 arm adopter files missing" "$root" \
    "adopter-set-empty the field names" \
    "adopter-set-empty the Default values" \
    "adopter-set-empty the ## headings"

  echo "    NOTE: S1060/S1061 — $arms mutation arms applied (the live skill is read through the same two rules)" >&2
fi

test_done
