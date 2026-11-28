#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 apply|remove LINUX_USERNAME" >&2
  exit 2
}

if [[ ${EUID} -ne 0 ]]; then
  echo "Run this script as root (for example, with sudo)." >&2
  exit 1
fi

[[ $# -eq 2 ]] || usage

operation=$1
username=$2

if ! uid=$(id -u -- "$username"); then
  echo "No such local user: $username" >&2
  exit 1
fi

if [[ ! $uid =~ ^[0-9]+$ ]]; then
  echo "Could not determine a numeric UID for $username." >&2
  exit 1
fi

case "$operation" in
  apply|remove) ;;
  *) usage ;;
esac

if [[ $operation == apply ]]; then
  for command_name in ss awk; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
      echo "Required command not found: $command_name" >&2
      exit 1
    fi
  done

  listeners=$(ss -H -ltn '( sport = :3128 )')
  if [[ -z $listeners ]] ||
    ! printf '%s\n' "$listeners" |
      awk '$4 == "127.0.0.1:3128" { found = 1; next } { other = 1 } END { exit !(found && !other) }'; then
    echo "Squid must listen only on 127.0.0.1:3128 before applying the rules." >&2
    exit 1
  fi
fi

for command_name in iptables ip6tables; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Required command not found: $command_name" >&2
    exit 1
  fi
done

chain="MINOR${uid}"

run_family() {
  local command_name=$1
  local loopback_address=$2

  if [[ $operation == apply ]]; then
    if ! "$command_name" -w -t filter -S "$chain" >/dev/null 2>&1; then
      "$command_name" -w -t filter -N "$chain"
      if [[ $command_name == iptables ]]; then
        "$command_name" -w -t filter -A "$chain" -o lo -d "$loopback_address" \
          -p tcp --dport 3128 -j ACCEPT
      fi
      "$command_name" -w -t filter -A "$chain" -j DROP
    else
      local rules
      rules=$("$command_name" -w -t filter -S "$chain")
      if [[ $command_name == iptables ]]; then
        if [[ $(printf '%s\n' "$rules" | wc -l) -ne 3 ]] ||
          ! "$command_name" -w -t filter -C "$chain" -o lo -d "$loopback_address" \
            -p tcp --dport 3128 -j ACCEPT ||
          ! "$command_name" -w -t filter -C "$chain" -j DROP; then
          echo "Unexpected rules in $chain for $command_name; inspect before proceeding." >&2
          exit 1
        fi
      elif [[ $(printf '%s\n' "$rules" | wc -l) -ne 2 ]] ||
        ! "$command_name" -w -t filter -C "$chain" -j DROP; then
        echo "Unexpected rules in $chain for $command_name; inspect before proceeding." >&2
        exit 1
      fi
    fi

    while "$command_name" -w -t filter -C OUTPUT -m owner --uid-owner "$uid" \
      -j "$chain" >/dev/null 2>&1; do
      "$command_name" -w -t filter -D OUTPUT -m owner --uid-owner "$uid" -j "$chain"
    done
    "$command_name" -w -t filter -I OUTPUT 1 -m owner --uid-owner "$uid" -j "$chain"
  else
    if "$command_name" -w -t filter -S "$chain" >/dev/null 2>&1; then
      while "$command_name" -w -t filter -C OUTPUT -m owner --uid-owner "$uid" \
        -j "$chain" >/dev/null 2>&1; do
        "$command_name" -w -t filter -D OUTPUT -m owner --uid-owner "$uid" -j "$chain"
      done
      "$command_name" -w -t filter -F "$chain"
      "$command_name" -w -t filter -X "$chain"
    fi

    while "$command_name" -w -t filter -C OUTPUT -m owner --uid-owner "$uid" \
      -j DROP >/dev/null 2>&1; do
      "$command_name" -w -t filter -D OUTPUT -m owner --uid-owner "$uid" -j DROP
    done
    "$command_name" -w -t filter -I OUTPUT 1 -m owner --uid-owner "$uid" -j DROP
  fi
}

run_family ip6tables ::1
run_family iptables 127.0.0.1

if [[ $operation == apply ]]; then
  echo "UID $uid can send outbound traffic only to the local IPv4 Squid proxy on port 3128."
  echo "IPv6 outbound traffic for UID $uid is blocked."
else
  echo "The proxy exception was removed. A DROP rule remains for UID $uid in IPv4 and IPv6."
fi
