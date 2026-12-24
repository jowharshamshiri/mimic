#!/bin/bash
# Copyright 2026 The mimic contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that mimic's tests find defects: breaks one thing in each of many copies of the can, and checks that the test
# named for it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. The tests run with proofs off,
# since the proofs would refuse most of these defects before a test ran.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
tests=()

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  [ "$only" = "  " ] || [[ $only == *" $name "* ]] || return 0
  names+=("$name")
  tests+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

# Bytes and cuts.
mutant token-mark tokens_are_letters_digits_and_fifteen_marks token.rt "|| byte == b'|'" ""
mutant token-range tokens_are_letters_digits_and_fifteen_marks token.rt "byte <= b'\\''" "byte <= b'('"
mutant space whitespace_is_trimmed_where_the_standard_says token.rt "byte == b'\\r'" "byte == 0x0c"
mutant value-delete a_wrong_parameter_is_skipped token.rt '&& byte != 0x7f' ''
mutant value-control a_wrong_parameter_is_not_set token.rt "byte >= b' '" 'byte >= 0x1f'
mutant value-tab values_are_written_in_quotes_if_they_need_them token.rt "!(byte == b'\\t' ||" '!(false ||'
mutant empty-name a_wrong_type_or_subtype_is_an_error token.rt $'if bytes.len() == 0 {\n        return false;' $'if bytes.len() == 0 {\n        return true;'
mutant lowercase a_type_has_its_parts token.rt 'byte.to_ascii_lowercase() as char' 'byte as char'
mutant start-untrimmed whitespace_is_trimmed_where_the_standard_says token.rt '!is_space(bytes[at])' 'true'
mutant end-untrimmed whitespace_is_trimmed_where_the_standard_says token.rt '!is_space(bytes[end - 1])' 'true'
mutant until-other a_wrong_parameter_is_skipped token.rt '|| bytes[at] == other' ''

# Reading.
mutant no-slash a_wrong_type_or_subtype_is_an_error parse.rt $'if rest.len() == 0 {\n        return Err(MimeError::InvalidSubtype)' $'if rest.len() == 0 {\n        return Err(MimeError::InvalidType)'
mutant subtype-untrimmed whitespace_is_trimmed_where_the_standard_says parse.rt 'lowercase(trim_end(&rest[..end]))' 'lowercase(&rest[..end])'
mutant limit there_are_a_thousand_parameters_at_most parse.rt 'found.len() < MAX_PARAMETERS' 'found.len() <= MAX_PARAMETERS'
mutant repeated of_a_repeated_name_the_first_counts parse.rt '&& find(&found, one.0.as_str()).is_none()' ''
mutant name-untrimmed whitespace_is_trimmed_where_the_standard_says parse.rt 'let text = trim_start(text);' 'let text = text;'
mutant after-quotes quoted_values_lose_their_quotes_and_escapes parse.rt "&after[until(after, b';', b';')..]" 'after'
mutant value-untrimmed whitespace_is_trimmed_where_the_standard_says parse.rt 'let value = trim_end(&rest[..end]);' 'let value = &rest[..end];'
mutant empty-value a_wrong_parameter_is_skipped parse.rt 'if value.len() == 0 { None } else { checked(name, value) }' 'checked(name, value)'
mutant value-unchecked a_wrong_parameter_is_skipped parse.rt 'if !is_value(value) {' 'if false {'
mutant escape quoted_values_lose_their_quotes_and_escapes parse.rt 'value.push(rest[0]);' 'value.push(byte);'
mutant last-backslash quoted_values_lose_their_quotes_and_escapes parse.rt $'} else {\n            value.push(byte);' $'} else if byte != b\'\\\\\' {\n            value.push(byte);'

# Writing.
mutant escape-backslash values_are_written_in_quotes_if_they_need_them write.rt "|| byte == b'\\\\'" ''
mutant quotes-always values_are_written_in_quotes_if_they_need_them write.rt 'if is_name(value) {' 'if false {'
mutant semicolon a_parameter_is_removed write.rt "out.push(b';');" "out.push(b',');"

# The type.
mutant slash a_type_is_made_of_two_tokens mime.rt "essence.push('/');" "essence.push(';');"
mutant subtype a_type_has_its_parts mime.rt "b'/') + 1..]" "b'/')..]"
mutant other-case a_type_has_its_parts mime.rt $'let name = lowercase(name.as_bytes())?;' 'let name = String::from(name);'
mutant iterator a_type_has_its_parts mime.rt '&left[1..]' '&left[left.len()..]'
mutant set-twice a_parameter_is_set_where_it_stands_or_at_the_end mime.rt 'Some(at) => self.parameters[at].1 = copy,' 'Some(_) => self.parameters.push((name, copy)),'
mutant set-unchecked a_wrong_parameter_is_not_set mime.rt 'if !is_value(value) {' 'if false {'
mutant set-limit there_are_a_thousand_parameters_at_most mime.rt '>= MAX_PARAMETERS' '> MAX_PARAMETERS'
mutant remove-first a_parameter_is_removed mime.rt 'self.parameters.remove(at);' 'self.parameters.remove(0);'
mutant json-ending groups_go_by_the_essence mime.rt 'essence.ends_with("+json")' 'essence.ends_with("json")'
mutant json-text groups_go_by_the_essence mime.rt '|| essence == "text/json"' ''
mutant xml-ending groups_go_by_the_essence mime.rt 'essence.ends_with("+xml")' 'essence.ends_with("xml")'
mutant xml-text groups_go_by_the_essence mime.rt '|| essence == "text/xml"' ''
mutant html groups_go_by_the_essence mime.rt 'self.essence() == "text/html"' 'self.subtype() == "html"'
mutant javascript groups_go_by_the_essence mime.rt '"text/livescript"' '"text/livescripts"'
mutant message errors_can_be_printed error.rt '"invalid subtype in a MIME type"' '"invalid type in a MIME type"'

[ ${#names[@]} -gt 0 ] || { echo "error: no mutant has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/mimic_test/test.log"; }

# Without a defect every test has to pass, or a failure would say nothing. Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status and not with failed tests: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:mimic_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  test=${tests[i]}
  if grep -E "$test.*(FAILED|failed)|(FAILED|failed).*$test" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $test fails"
  else
    echo "MISSED  $name: the test $test does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
