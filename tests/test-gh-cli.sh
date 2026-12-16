#!/usr/bin/env bash
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASEDIR="$(cd "$SCRIPT_DIR/.." && pwd)"
GH_CLI_ZSH="$BASEDIR/config/zsh/plugins/manjaro-cachy-os-kde-dotfiles/gh-cli.zsh"

TEST_TEMP_DIR="$(mktemp -d /tmp/test-gh-cli-XXXXXX)"
trap 'rm -rf "$TEST_TEMP_DIR"' EXIT

MOCK_BIN="$TEST_TEMP_DIR/bin"
mkdir -p "$MOCK_BIN"

echo "=== Running gh-cli-get-pr-review-comments Test Suite ==="

echo "--- Test 1: Missing PR number returns error and usage ---"
set +e
missing_out="$(zsh -c "source '$GH_CLI_ZSH'; gh-cli-get-pr-review-comments" 2>&1)"
missing_rc=$?
set -e

if [ "$missing_rc" -ne 1 ]; then
  echo "FAIL: Expected return code 1 when PR_ID is missing, got $missing_rc"
  exit 1
fi
if [[ "$missing_out" != *"Error: Missing PR number."* ]] || [[ "$missing_out" != *"Usage: gh-cli-get-pr-review-comments <PR_ID>"* ]]; then
  echo "FAIL: Unexpected output for missing PR_ID: $missing_out"
  exit 1
fi
echo "PASS: Missing PR number handled properly"

echo "--- Test 2: GraphQL query fields and line number formatting ---"
cat << 'EOF' > "$MOCK_BIN/gh"
#!/usr/bin/env bash
set -eo pipefail

jq_filter=""
query_str=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --jq)
      jq_filter="$2"
      shift 2
      ;;
    -f)
      if [[ "$2" == query=* ]]; then
        query_str="${2#query=}"
      fi
      shift 2
      ;;
    *)
      shift
      ;;
  esac
done

for field in line startLine originalLine originalStartLine; do
  if [[ "$query_str" != *"$field"* ]]; then
    echo "MOCK_GH_ERROR: GraphQL query missing field '$field'" >&2
    exit 2
  fi
done

cat << 'JSON' | jq -r "$jq_filter"
{
  "data": {
    "repository": {
      "pullRequest": {
        "reviewThreads": {
          "nodes": [
            {
              "isResolved": false,
              "path": "src/single.ts",
              "line": 42,
              "startLine": null,
              "originalLine": 40,
              "originalStartLine": null,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "alice" },
                    "body": "Single line comment",
                    "url": "https://github.com/org/repo/pull/1#discussion_r1"
                  }
                ]
              }
            },
            {
              "isResolved": false,
              "path": "src/same-start-end.ts",
              "line": 15,
              "startLine": 15,
              "originalLine": 15,
              "originalStartLine": 15,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "bob" },
                    "body": "Same start and end line",
                    "url": "https://github.com/org/repo/pull/1#discussion_r2"
                  }
                ]
              }
            },
            {
              "isResolved": false,
              "path": "src/range.ts",
              "line": 20,
              "startLine": 10,
              "originalLine": 18,
              "originalStartLine": 8,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "charlie" },
                    "body": "Multi-line comment",
                    "url": "https://github.com/org/repo/pull/1#discussion_r3"
                  }
                ]
              }
            },
            {
              "isResolved": false,
              "path": "src/outdated-single.ts",
              "line": null,
              "startLine": null,
              "originalLine": 55,
              "originalStartLine": null,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "dana" },
                    "body": "Outdated single line comment",
                    "url": "https://github.com/org/repo/pull/1#discussion_r4"
                  }
                ]
              }
            },
            {
              "isResolved": false,
              "path": "src/outdated-range.ts",
              "line": null,
              "startLine": null,
              "originalLine": 18,
              "originalStartLine": 12,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "eve" },
                    "body": "Outdated multi-line comment",
                    "url": "https://github.com/org/repo/pull/1#discussion_r5"
                  }
                ]
              }
            },
            {
              "isResolved": false,
              "path": "src/file-level.ts",
              "line": null,
              "startLine": null,
              "originalLine": null,
              "originalStartLine": null,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "frank" },
                    "body": "File-level comment",
                    "url": "https://github.com/org/repo/pull/1#discussion_r6"
                  }
                ]
              }
            },
            {
              "isResolved": true,
              "path": "src/resolved.ts",
              "line": 99,
              "startLine": null,
              "originalLine": 99,
              "originalStartLine": null,
              "comments": {
                "nodes": [
                  {
                    "author": { "login": "grace" },
                    "body": "Resolved comment",
                    "url": "https://github.com/org/repo/pull/1#discussion_r7"
                  }
                ]
              }
            }
          ]
        }
      }
    }
  }
}
JSON
EOF
chmod +x "$MOCK_BIN/gh"

actual_out="$(PATH="$MOCK_BIN:$PATH" zsh -c "source '$GH_CLI_ZSH'; gh-cli-get-pr-review-comments 123")"

expected_headers=(
  "File: src/single.ts:42"
  "File: src/same-start-end.ts:15"
  "File: src/range.ts:10-20"
  "File: src/outdated-single.ts:55"
  "File: src/outdated-range.ts:12-18"
  "File: src/file-level.ts"
)

for header in "${expected_headers[@]}"; do
  if ! grep -Fxq "$header" <<< "$actual_out"; then
    echo "FAIL: Expected header '$header' not found in output:"
    echo "$actual_out"
    exit 1
  fi
done

if grep -Fq "src/resolved.ts" <<< "$actual_out"; then
  echo "FAIL: Resolved comment should not appear in output"
  exit 1
fi

echo "PASS: All line number and range formatting cases verified"
echo "All tests passed successfully!"
