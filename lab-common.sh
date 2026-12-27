# ==============================================================================
# lab-common.sh — helpers sourced by the lab's scripts
#
#   dir_out, srv_out   read a Terraform output from 01-directory, 02-servers
#   login_password     a user's password, from Terraform's state
#   fill               read a script and fill in its @NAME@ blanks
#   linux_run          run a bash script as root on a Linux VM
#   windows_run        run a PowerShell script as SYSTEM on the Windows VM
#   wait_for           repeat a check until it prints READY
#
# The VM scripts go through Azure Run Command, which needs no open port and
# no password: the DC has no public IP at all.
# ==============================================================================

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

dir_out() { terraform -chdir="${LAB_DIR}/01-directory" output -raw "$1"; }
srv_out() { terraform -chdir="${LAB_DIR}/02-servers" output -raw "$1"; }

login_password() {
  terraform -chdir="${LAB_DIR}/01-directory" output -json logins \
    | jq -r --arg u "$1" '.[$u].password'
}

# fill FILE NAME=VALUE...: FILE with each @NAME@ replaced by its VALUE. The
# quotes matter: bash would read a bare & in a value as "the match".
fill() {
  local text pair
  text=$(<"${LAB_DIR}/scripts/$1")
  shift
  for pair in "$@"; do
    text=${text//"@${pair%%=*}@"/"${pair#*=}"}
  done
  printf '%s\n' "${text}"
}

# took START: "<m>m<ss>s" since START (a $SECONDS value).
took() { printf '%dm%02ds' $(((SECONDS - $1) / 60)) $(((SECONDS - $1) % 60)); }

# ------------------------------------------------------------------------------
# run_command RG VM COMMAND_ID SCRIPT
# ------------------------------------------------------------------------------
#
# The script goes in as a file, so nothing in it lands on a command line.
# A VM runs one Run Command at a time and refuses a second with a Conflict,
# so that case is retried.
# ------------------------------------------------------------------------------

run_command() {
  local rg=$1 vm=$2 id=$3 script=$4 dir rc=1
  dir=$(mktemp -d)
  printf '%s\n' "${script}" > "${dir}/script"
  for _ in $(seq 1 10); do
    if az vm run-command invoke -g "${rg}" -n "${vm}" --command-id "${id}" \
        --scripts "@${dir}/script" -o json \
        > "${dir}/out" 2> "${dir}/err"; then
      rc=0
      break
    fi
    grep -qi "conflict\|in progress" "${dir}/err" || break
    sleep 10
  done
  if [[ ${rc} -eq 0 ]]; then cat "${dir}/out"; else cat "${dir}/err" >&2; fi
  rm -rf "${dir}"
  return ${rc}
}

# Linux answers in one message with [stdout] and [stderr] sections.
linux_run() {
  local out
  out=$(run_command "$1" "$2" RunShellScript "$3") || return 1
  jq -r '.value[0].message' <<<"${out}" \
    | sed -n '/^\[stdout\]$/,/^\[stderr\]$/p' | sed '1d;$d'
}

# Windows answers with stdout and stderr as separate values. A script that
# throws still counts as a success to Azure, so its errors are passed on.
windows_run() {
  local out
  out=$(run_command "$(dir_out resource_group)" "$(srv_out windows_vm)" \
    RunPowerShellScript "$1") || return 1
  jq -r '.value[] | select(.code | contains("StdErr")) | .message' \
    <<<"${out}" | sed '/^$/d' >&2
  jq -r '.value[] | select(.code | contains("StdOut")) | .message' <<<"${out}"
}

# wait_for WHAT TRIES COMMAND...: until COMMAND's output holds READY.
wait_for() {
  local what=$1 tries=$2 i
  shift 2
  echo "NOTE: Waiting for ${what}."
  for ((i = 1; i <= tries; i++)); do
    if [[ "$("$@" 2>/dev/null || true)" == *READY* ]]; then
      echo "NOTE: Ready: ${what}."
      return 0
    fi
    sleep 10
  done
  echo "ERROR: Timed out waiting for ${what}." >&2
  return 1
}
