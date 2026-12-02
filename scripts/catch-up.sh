#!/usr/bin/env bash
# catch-up.sh
# Purpose: Put your namespace in the state a lab expects, so you can start that lab.
#
# The script deletes the workshop objects in your namespace.
# Then it applies the end state of every earlier lab and records their progress.
# Use it to join late, to skip ahead, or to go back and repeat a lab.
#
# Examples:
#   ./scripts/catch-up.sh 4            # ready to start Lab 4
#   ./scripts/catch-up.sh 1            # clean namespace, ready to start Lab 1
#   ./scripts/catch-up.sh 6 --dry-run  # show what would happen
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONTEXT="${OC_CONTEXT:-cluster}"
NAMESPACE="${WORKSHOP_NAMESPACE:-}"
USER_ID="${WORKSHOP_USER:-}"
DRY_RUN=0
ASSUME_YES=0
LAB=""
TIMEOUT="180s"

# Exercise ids in order. Index 0 is the setup page.
EXERCISES=(00-setup 01-pods 02-deploy 03-ingress 04-config 05-resources 06-gitops)

usage() {
  cat <<'USAGE'
Usage: catch-up.sh LAB [options]

Prepare your namespace to start LAB (1-6).
Everything before LAB is applied for you and recorded as done.
Workshop objects from later labs are deleted.

Options:
  --context NAME     oc context (default: cluster, or OC_CONTEXT)
  --namespace NAME   Namespace (default: WORKSHOP_NAMESPACE)
  --user ID          Student id for progress records (default: WORKSHOP_USER)
  --yes              Do not ask before deleting objects
  --dry-run          Print the plan and rendered YAML; change nothing
  -h, --help         Show this help

Requires: oc. Uses envsubst, or scripts/envsubst-shim.sh when it is missing.
LAB 4 and later also need APPS_DOMAIN for the Ingress host.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --context)   CONTEXT="${2:?--context requires a value}"; shift 2 ;;
    --namespace) NAMESPACE="${2:?--namespace requires a value}"; shift 2 ;;
    --user)      USER_ID="${2:?--user requires a value}"; shift 2 ;;
    --yes|-y)    ASSUME_YES=1; shift ;;
    --dry-run)   DRY_RUN=1; shift ;;
    -h|--help)   usage; exit 0 ;;
    -*)          echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    *)
      if [[ -n "${LAB}" ]]; then
        echo "Only one LAB is allowed." >&2; exit 1
      fi
      LAB="$1"; shift ;;
  esac
done

if ! [[ "${LAB}" =~ ^[1-6]$ ]]; then
  echo "LAB must be a number from 1 to 6." >&2
  usage >&2
  exit 1
fi
if [[ -z "${NAMESPACE}" || -z "${USER_ID}" ]]; then
  echo "WORKSHOP_NAMESPACE and WORKSHOP_USER must be set (or pass --namespace and --user)." >&2
  echo "Run 'source myenv.sh' first." >&2
  exit 1
fi
if [[ "${LAB}" -ge 4 && -z "${APPS_DOMAIN:-}" ]]; then
  echo "APPS_DOMAIN must be set to catch up to Lab ${LAB} (the Ingress host uses it)." >&2
  exit 1
fi
command -v oc >/dev/null 2>&1 || { echo "Required command not found: oc" >&2; exit 1; }

# shellcheck source=envsubst-shim.sh
source "${ROOT}/scripts/envsubst-shim.sh"

# Files that make up the end state of Lab LAB-1, in apply order.
# Each entry is "plain:<file>" or "subst:<file>" (envsubst first).
manifests_for() {
  case "$1" in
    1) ;;
    2) echo "plain:01-pods/multi-container-pod.yaml" ;;
    3) echo "plain:02-deploy/deployment.yaml"
       echo "plain:02-deploy/service.yaml" ;;
    4) echo "plain:02-deploy/deployment.yaml"
       echo "plain:02-deploy/service.yaml"
       echo "subst:03-ingress/ingress.yaml"
       echo "plain:03-ingress/route.yaml" ;;
    5) echo "plain:04-config/configmap.yaml"
       echo "plain:04-config/secret.yaml"
       echo "plain:04-config/deployment.yaml"
       echo "plain:02-deploy/service.yaml"
       echo "subst:03-ingress/ingress.yaml"
       echo "plain:03-ingress/route.yaml" ;;
    6) echo "plain:04-config/configmap.yaml"
       echo "plain:04-config/secret.yaml"
       echo "plain:05-resources/deployment.yaml"
       echo "plain:02-deploy/service.yaml"
       echo "subst:03-ingress/ingress.yaml"
       echo "plain:03-ingress/route.yaml" ;;
  esac
}

ocx() { oc --context "${CONTEXT}" -n "${NAMESPACE}" "$@"; }

render() {
  local kind="${1%%:*}" file="${ROOT}/${1#*:}"
  if [[ "${kind}" == "subst" ]]; then
    WORKSHOP_NAMESPACE="${NAMESPACE}" envsubst < "${file}"
  else
    cat "${file}"
  fi
}

echo "Catch up to Lab ${LAB}"
echo "Context:   ${CONTEXT}"
echo "Namespace: ${NAMESPACE}"
echo "User:      ${USER_ID}"
[[ "${DRY_RUN}" -eq 1 ]] && echo "Mode:      dry-run"
echo

if [[ "${DRY_RUN}" -eq 1 ]]; then
  echo "Would delete: Application workshop-web, objects labeled app=workshop-web, progress records."
  echo
  while read -r entry; do
    [[ -z "${entry}" ]] && continue
    echo "--- ${entry#*:}"
    render "${entry}"
  done < <(manifests_for "${LAB}")
  echo
  echo "Would record progress for: ${EXERCISES[*]:0:${LAB}}"
  exit 0
fi

if ! oc --context "${CONTEXT}" whoami >/dev/null 2>&1; then
  echo "Cannot talk to context '${CONTEXT}'. Log in first, or pass --context." >&2
  exit 1
fi

if [[ "${ASSUME_YES}" -eq 0 ]]; then
  if [[ ! -t 0 ]]; then
    echo "Refusing to delete objects without a terminal. Pass --yes." >&2
    exit 1
  fi
  read -r -p "This deletes the workshop objects in ${NAMESPACE}. Continue? [y/N] " answer
  [[ "${answer}" =~ ^[Yy]$ ]] || { echo "Stopped."; exit 1; }
fi

echo "==> Remove the workshop objects"
# Delete the Application first. With selfHeal it would recreate what we delete next.
# The Application has no resources finalizer, so its objects stay; the label delete removes them.
if oc --context "${CONTEXT}" explain application.argoproj.io >/dev/null 2>&1; then
  ocx delete application.argoproj.io workshop-web --ignore-not-found=true --wait=true
fi
ocx delete deployment,pod,service,route,ingress,configmap,secret \
  -l app=workshop-web --ignore-not-found=true --wait=true
ocx delete configmap -l workshop.redhat.com/progress=true --ignore-not-found=true

echo
echo "==> Apply the end state of the earlier labs"
applied_deploy=0
applied_pod=0
while read -r entry; do
  [[ -z "${entry}" ]] && continue
  render "${entry}" | ocx apply -f -
  [[ "${entry}" == *deployment.yaml ]] && applied_deploy=1
  [[ "${entry}" == *pod.yaml ]] && applied_pod=1
done < <(manifests_for "${LAB}")

echo
echo "==> Record progress"
for ((i = 0; i < LAB; i++)); do
  EXERCISE_ID="${EXERCISES[$i]}" WORKSHOP_USER="${USER_ID}" WORKSHOP_NAMESPACE="${NAMESPACE}" \
    envsubst < "${ROOT}/instructor/progress-configmap.yaml" | oc --context "${CONTEXT}" apply -f -
done

echo
echo "==> Wait for the app"
if [[ "${applied_deploy}" -eq 1 ]]; then
  ocx rollout status deployment/workshop-web --timeout="${TIMEOUT}"
elif [[ "${applied_pod}" -eq 1 ]]; then
  ocx wait pod/workshop-web --for=condition=Ready --timeout="${TIMEOUT}"
else
  echo "Nothing to wait for."
fi

echo
echo "Done. Your namespace is ready for Lab ${LAB}."
