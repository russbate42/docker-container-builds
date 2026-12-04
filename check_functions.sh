#!/usr/bin/env bash

check_mount() {
  step "Checking the folder to mount: ${BOLD}${dir}${RST}"

  if [[ $dir_p == / ]]; then
    danger "this is the root filesystem: the agent could read every file you can."
    return
  fi
  if [[ $dir_p == "$home_p" ]]; then
    danger "this is your home directory: SSH keys, browser profiles, documents, all of it."
    return
  fi
  if [[ $home_p == "$dir_p"/* ]]; then
    danger "this folder contains your home directory."
    return
  fi
  if [[ $dir_p =~ ^/mnt/[a-z](/[Uu]sers(/[^/]+)?)?/?$ ]]; then
    danger "this is a Windows drive or user profile (WSL). Mount a project folder instead."
    return
  fi

  local x
  for x in .ssh .gnupg .aws .azure .kube .docker .password-store .mozilla \
           .config/google-chrome Library/Keychains; do
    if [[ -e $dir_p/$x ]]; then
      danger "contains ${x}/, which usually holds credentials. Is this a home directory?"
    fi
  done

  local hits f
  hits=$(find "$dir_p" -maxdepth 3 \( -name .git -o -name node_modules \) -prune -o \
           -type f \( -name 'id_rsa' -o -name 'id_ecdsa' -o -name 'id_ed25519' \
           -o -name '*.pem' -o -name '*.p12' -o -name '*.pfx' -o -name '*.kdbx' \) \
           -print 2>/dev/null | head -n 5 || true)
  if [[ -n $hits ]]; then
    warn "found files that look like private keys or key stores:"
    while IFS= read -r f; do detail "${f#"$dir_p"/}"; done <<<"$hits"
  fi

  hits=$(find "$dir_p" -maxdepth 2 \( -name .git -o -name node_modules \) -prune -o \
           -type f \( -name '.env' -o -name '.env.*' -o -name '*.env' -o -name '.envrc' \) \
           ! -name '*.example' ! -name '*.sample' -print 2>/dev/null | head -n 5 || true)
  if [[ -n $hits ]]; then
    warn "found env files; the agent can read any secrets in them:"
    while IFS= read -r f; do detail "${f#"$dir_p"/}"; done <<<"$hits"
  fi

  if (( clean )); then
    ok "nothing obviously sensitive (a heuristic, not a guarantee)."
  fi
}

check_rcfile() {
  step "Checking rcfile: ${BOLD}${rcfile}${RST}"
  [[ -f $rcfile ]] || die "Not a file: $rcfile"
  warn "the agent can read this file. Read-only means it can't change it, not that it can't see it."

  local hits l
  hits=$(grep -inE '^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_]*(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL)[A-Za-z0-9_]*=' "$rcfile" \
         | sed -E 's/^([0-9]+):[[:space:]]*(export[[:space:]]+)?([A-Za-z0-9_]+)=.*/line \1: \3/' || true)
  if [[ -n $hits ]]; then
    danger "it appears to set secrets (values not shown):"
    while IFS= read -r l; do detail "$l"; done <<<"$hits"
    detail "Move these to the secrets file (-s), with keys made for the box."
  fi
}

check_env() {
  step "Checking -e variables"
  local spec name name_uc
  for spec in "${envspecs[@]}"; do
    name=${spec%%=*}
    name_uc=$(printf '%s' "$name" | tr '[:lower:]' '[:upper:]')
    if [[ $name_uc =~ (KEY|TOKEN|SECRET|PASS) ]]; then
      if [[ $spec == *=* ]]; then
        warn "-e $name=...: the value is now in your shell history and visible in 'ps'. Use the secrets file (-s)."
      else
        warn "-e $name copies a secret from your host shell. Use the secrets file (-s) with a key made for the box."
      fi
    fi
  done
  if (( clean )); then
    ok "passing: ${envspecs[*]%%=*}"
  fi
}

check_secrets() {
  step "Checking secrets file: ${BOLD}${secrets}${RST}"

  local perms names
  perms=$(stat -c '%a' "$secrets" 2>/dev/null || stat -f '%Lp' "$secrets")
  if [[ $perms == *00 ]]; then
    ok "permissions $perms (only you can read it)"
  else
    danger "permissions are $perms, so other accounts on this machine can read it."
    detail "Fix: ${BLU}chmod 600 \"$secrets\"${RST}"
  fi

  if [[ $secrets == "$dir_p"/* ]]; then
    danger "it's inside the mounted folder, so the agent can read the file itself and git might commit it."
  fi

  if grep -qE '^[[:space:]]*export[[:space:]]' "$secrets"; then
    warn "remove 'export': this is a docker env file, not a shell script."
  fi
  if grep -qE "^[A-Za-z_][A-Za-z0-9_]*=[\"']" "$secrets"; then
    warn "a value starts with a quote. Docker keeps quotes as part of the value; write KEY=value."
  fi

  names=$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=.' "$secrets" | cut -d= -f1 | tr '\n' ' ' || true)
  if [[ -n $names ]]; then
    ok "will pass: ${BOLD}${names}${RST}(values not shown)"
  else
    warn "no KEY=value lines found; nothing will be passed."
  fi
}
