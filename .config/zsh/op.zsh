# Run a command with secrets from the per-project env file, resolved by the agent
# service account so no 1Password unlock prompt fires. Plain `op` keeps using the
# personal account because the token is only set for this one process.
opa() {
  local env_file="${OP_ENV_FILE:-.env.op}"
  local token

  if [[ ! -f "$env_file" ]]; then
    echo "opa: $env_file not found (set OP_ENV_FILE to override)" >&2
    return 1
  fi
  token="$(op-sa-token get)" || token=""
  if [[ -z "$token" ]]; then
    echo "opa: no service account token stored, run agent-bootstrap" >&2
    return 1
  fi

  OP_SERVICE_ACCOUNT_TOKEN="$token" op run --env-file="$env_file" -- "$@"
}
