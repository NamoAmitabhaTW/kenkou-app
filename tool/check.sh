#!/usr/bin/env bash
# Runs flutter analyze and flutter test and prints a summary; full output goes to build/check/ (analyze.txt, test.txt, test.json).
#
#   tool/check.sh                  analyze + all tests
#   tool/check.sh analyze          analyze only
#   tool/check.sh test [path...]   tests only (files or directories)
#
# Exits 0 if everything passes, 1 otherwise.
set -uo pipefail

cd "$(dirname "$0")/.."
out=build/check
mkdir -p "$out"

mode=${1:-all}
[ $# -gt 0 ] && shift
status=0

run_analyze() {
  local log=$out/analyze.txt
  flutter analyze --no-pub >"$log" 2>&1
  local code=$?
  # Issue line format: "  error • message • lib/a.dart:1:2 • rule"
  local issues
  issues=$(grep -E '^ *(error|warning|info) •' "$log")
  if [ $code -eq 0 ] && [ -z "$issues" ]; then
    echo "analyze: no issues"
    return 0
  fi
  local n
  n=$(printf '%s\n' "$issues" | grep -c . || true)
  echo "analyze: ${n} issues (full output: ${log})"
  printf '%s\n' "$issues" | head -30 | sed 's/^ */  /'
  [ "$n" -gt 30 ] && echo "  … $((n - 30)) more"
  [ "$n" -eq 0 ] && tail -5 "$log" | sed 's/^/  /'
  return 1
}

run_test() {
  local log=$out/test.txt
  local start=$SECONDS
  flutter test --no-pub -r expanded --file-reporter "json:$out/test.json" "$@" >"$log" 2>&1
  local code=$?
  local secs=$((SECONDS - start))
  # Last line looks like "01:23 +883: All tests passed!" or "01:23 +880 -3: Some tests failed."
  local last
  last=$(grep -E '^[0-9:]+ \+[0-9]+' "$log" | tail -1)
  local pass fail skip
  pass=$(printf '%s' "$last" | sed -nE 's/^[0-9:]+ \+([0-9]+).*/\1/p')
  skip=$(printf '%s' "$last" | sed -nE 's/.* ~([0-9]+).*/\1/p')
  fail=$(printf '%s' "$last" | sed -nE 's/.* -([0-9]+):.*/\1/p')
  local summary="test: ${pass:-0} passed"
  [ -n "$skip" ] && summary="${summary}, ${skip} skipped"
  [ -n "$fail" ] && summary="${summary}, ${fail} failed"
  summary="${summary} (${secs}s)"
  if [ $code -eq 0 ]; then
    echo "$summary"
    return 0
  fi
  echo "${summary} (full output: ${log})"
  # For each failure: file, test name, first lines of the error, first location in test/ or lib/
  python3 - "$out/test.json" "$PWD/" <<'PY'
import json, re, sys
path, root = sys.argv[1], sys.argv[2]
names, suites, errors, prints, failed = {}, {}, {}, {}, []
for line in open(path, encoding='utf-8'):
    try:
        e = json.loads(line)
    except ValueError:
        continue
    t = e.get('type')
    if t == 'suite':
        suites[e['suite']['id']] = e['suite']['path'].replace(root, '')
    elif t == 'testStart':
        names[e['test']['id']] = (e['test']['suiteID'], e['test']['name'])
    elif t == 'error':
        errors.setdefault(e['testID'], []).append(e)
    elif t == 'print':
        prints.setdefault(e['testID'], []).append(e['message'])
    elif t == 'testDone' and e['result'] != 'success' and not e.get('hidden'):
        failed.append(e['testID'])
for tid in failed[:10]:
    suite, name = names.get(tid, (None, '?'))
    print(f"  ✗ {suites.get(suite, '?')}: {name}")
    for err in errors.get(tid, [])[:1]:
        text, stack = err['error'], err.get('stackTrace', '')
        # Widget test errors are printed via print (the "EXCEPTION CAUGHT BY ..." block)
        if text.startswith('Test failed. See exception logs above'):
            log = '\n'.join(prints.get(tid, []))
            m = re.search(r'EXCEPTION CAUGHT BY[^\n]*\n(.*?)(?:When the exception was thrown|$)', log, re.S)
            if m:
                text, stack = m.group(1), log[m.end():]
        lines = [l for l in text.splitlines() if l.strip()]
        for l in lines[:6]:
            print('      ' + l.strip()[:160])
        m = re.search(r'(?<![\w/:])((?:test|lib|integration_test)/[^\s:]+\.dart[ :]\d+(?::\d+)?)', stack)
        if m:
            print('      at ' + m.group(1))
if len(failed) > 10:
    print(f'  … {len(failed) - 10} more')
PY
  if [ -z "$fail" ]; then
    # No test results (e.g. compile error): print the last lines
    tail -15 "$log" | sed 's/^/  /'
  fi
  return 1
}

case $mode in
  all)
    run_analyze || status=1
    run_test || status=1
    ;;
  analyze)
    run_analyze || status=1
    ;;
  test)
    run_test "$@" || status=1
    ;;
  *)
    echo "usage: tool/check.sh [all|analyze|test [path...]]" >&2
    exit 2
    ;;
esac
exit $status
