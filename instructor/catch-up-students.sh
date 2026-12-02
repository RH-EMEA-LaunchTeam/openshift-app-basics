#!/usr/bin/env bash
# Put many student namespaces in the state a lab expects.
# Runs scripts/catch-up.sh once per student id, as cluster-admin.
#
# Defaults: student-01 .. student-20 on context "cluster".
#
# Examples:
#   APPS_DOMAIN=apps.cluster.example.com ./instructor/catch-up-students.sh --lab 4
#   ./instructor/catch-up-students.sh --lab 2 --students student-03,student-07
#   ./instructor/catch-up-students.sh --lab 6 --count 25 --dry-run
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CATCH_UP="${ROOT}/../scripts/catch-up.sh"
CONTEXT="${OC_CONTEXT:-cluster}"
PREFIX="student"
START=1
COUNT=20
PAD=2
DRY_RUN=0
STUDENTS_CSV=""
LAB=""

usage() {
  cat <<'USAGE'
Usage: catch-up-students.sh --lab N [options]

Prepare each student namespace to start Lab N (1-6).
Deletes the workshop objects in each namespace, applies the earlier labs,
and records their progress. The namespace and user are the student id.

Options:
  --lab N            Lab to start (required, 1-6)
  --count N          Number of students (default: 20)
  --start N          First number when using --prefix (default: 1)
  --prefix NAME      Id prefix (default: student) -> student-01, student-02, ...
  --pad N            Zero-pad width for numbers (default: 2)
  --students LIST    Comma-separated ids (overrides --count/--prefix/--start)
  --context NAME     oc context (default: cluster, or OC_CONTEXT)
  --dry-run          Print what would happen; do not change the cluster
  -h, --help         Show this help

Lab 4 and later need APPS_DOMAIN in the environment.
Requires: oc, and cluster-admin on the target context.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --lab)      LAB="${2:?--lab requires a value}"; shift 2 ;;
    --count)    COUNT="${2:?--count requires a value}"; shift 2 ;;
    --start)    START="${2:?--start requires a value}"; shift 2 ;;
    --prefix)   PREFIX="${2:?--prefix requires a value}"; shift 2 ;;
    --pad)      PAD="${2:?--pad requires a value}"; shift 2 ;;
    --students) STUDENTS_CSV="${2:?--students requires a value}"; shift 2 ;;
    --context)  CONTEXT="${2:?--context requires a value}"; shift 2 ;;
    --dry-run)  DRY_RUN=1; shift ;;
    -h|--help)  usage; exit 0 ;;
    *)          echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

if ! [[ "${LAB}" =~ ^[1-6]$ ]]; then
  echo "--lab must be a number from 1 to 6." >&2
  usage >&2
  exit 1
fi

# shellcheck source=student-ids.sh
source "${ROOT}/student-ids.sh"
build_student_ids || exit 1

extra=(--context "${CONTEXT}" --yes)
[[ "${DRY_RUN}" -eq 1 ]] && extra+=(--dry-run)

echo "Students: ${#students[@]}"
echo "Lab:      ${LAB}"
echo "Context:  ${CONTEXT}"
echo

failed=()
for student in "${students[@]}"; do
  echo "########## ${student}"
  if ! "${CATCH_UP}" "${LAB}" --namespace "${student}" --user "${student}" "${extra[@]}"; then
    failed+=("${student}")
  fi
  echo
done

if [[ "${#failed[@]}" -gt 0 ]]; then
  echo "Failed for: ${failed[*]}" >&2
  exit 1
fi
if [[ "${DRY_RUN}" -eq 1 ]]; then
  echo "Dry-run complete. No objects were changed."
else
  echo "All ${#students[@]} namespaces are ready for Lab ${LAB}."
fi
