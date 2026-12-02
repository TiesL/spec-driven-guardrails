#!/usr/bin/env bash
# Small, disposable case-directory fixture for S838-S840.
runner829_fixture() {
  RUNNER829_DIR="$SANDBOX/runner829"
  mkdir -p "$RUNNER829_DIR/test/cases" "$RUNNER829_DIR/bin" "$RUNNER829_DIR/captured"
  cp "$TEST_REPO_ROOT/test/run.sh" "$RUNNER829_DIR/test/run.sh"
  cat > "$RUNNER829_DIR/bin/rm" <<'SH'
#!/usr/bin/env bash
# Preserve only timing artifacts just before the runner's cleanup trap.
for arg in "$@"; do
  if [ -d "$arg" ] && [ -n "${RUNNER829_CAPTURE:-}" ]; then
    find "$arg" -name '*.timing' -type f -exec cp {} "$RUNNER829_CAPTURE"/ \;
  fi
done
/bin/rm "$@"
SH
  chmod +x "$RUNNER829_DIR/bin/rm"
}
runner829_case() {
  local name="$1" body="$2"
  printf '#!/usr/bin/env bash\n%s\n' "$body" > "$RUNNER829_DIR/test/cases/$name.sh"
}
runner829_run() {
  local label="$1" selector="$2" fragment="${3:-}" status
  if [ "$selector" = unset ]; then
    env -u TEST_SHARD PATH="$RUNNER829_DIR/bin:$PATH" RUNNER829_CAPTURE="$RUNNER829_DIR/captured" TEST_JOBS=2 \
      /bin/bash "$RUNNER829_DIR/test/run.sh" "$fragment" > "$RUNNER829_DIR/$label.out" 2>&1
    status=$?
  else
    TEST_SHARD="$selector" PATH="$RUNNER829_DIR/bin:$PATH" RUNNER829_CAPTURE="$RUNNER829_DIR/captured" TEST_JOBS=2 \
      /bin/bash "$RUNNER829_DIR/test/run.sh" "$fragment" > "$RUNNER829_DIR/$label.out" 2>&1
    status=$?
  fi
  echo "$status" > "$RUNNER829_DIR/$label.rc"
}
