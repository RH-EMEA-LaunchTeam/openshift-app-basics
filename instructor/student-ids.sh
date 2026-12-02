#!/usr/bin/env bash
# student-ids.sh
# Purpose: Build the list of student ids. Shared by the instructor scripts.
#
# Source this file, set the variables below, then call build_student_ids.
# The result is in the array "students".
#
#   STUDENTS_CSV  Comma-separated ids. When set, the other variables are ignored.
#   PREFIX        Id prefix, such as "student"
#   START         First number
#   COUNT         How many ids
#   PAD           Zero-pad width

build_student_ids() {
  students=()
  if [[ -n "${STUDENTS_CSV}" ]]; then
    IFS=',' read -r -a students <<< "${STUDENTS_CSV}"
  else
    if ! [[ "${COUNT}" =~ ^[0-9]+$ && "${COUNT}" -ge 1 ]]; then
      echo "--count must be a positive integer" >&2
      return 1
    fi
    if ! [[ "${START}" =~ ^[0-9]+$ && "${START}" -ge 0 ]]; then
      echo "--start must be a non-negative integer" >&2
      return 1
    fi
    if ! [[ "${PAD}" =~ ^[0-9]+$ && "${PAD}" -ge 1 ]]; then
      echo "--pad must be a positive integer" >&2
      return 1
    fi
    local end=$((START + COUNT - 1)) i
    for ((i = START; i <= end; i++)); do
      students+=("$(printf "%s-%0${PAD}d" "${PREFIX}" "${i}")")
    done
  fi

  # Trim whitespace around ids from --students
  local cleaned=() id
  for id in "${students[@]}"; do
    id="$(echo "${id}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [[ -z "${id}" ]] && continue
    cleaned+=("${id}")
  done
  students=("${cleaned[@]}")

  if [[ "${#students[@]}" -eq 0 ]]; then
    echo "No student ids to use." >&2
    return 1
  fi
}
