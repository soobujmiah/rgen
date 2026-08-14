# Security Policy

## Reporting a vulnerability

If you find a security issue in RGEN, **do not open a public issue**.
Use GitHub's private vulnerability reporting instead: open the
repository → **Security** tab → **Report a vulnerability**, and
include:

- a short description of the issue,
- steps to reproduce it (if available),
- affected versions.

## Keeping credentials out of this repository

The `Security Scan` workflow (Gitleaks) checks **every push and pull
request** against 150+ secret patterns (GitHub tokens, AWS keys,
private keys, `.env` files, ...) and re-scans the full history weekly.

If the scan ever flags a leak, or you realise you exposed a token:

1. **Revoke the credential immediately.** Deleting the commit is *not*
   enough - anyone who saw the secret can still use it.
   - GitHub personal access tokens: Settings → Developer settings →
     Personal access tokens → revoke → create a new one scoped to just
     this repository (fine-grained tokens are recommended).
2. Purge the secret from Git history (e.g. `git filter-repo`).
3. Never authenticate by embedding a token in the clone URL
   (`https://TOKEN@github.com/...`). Prefer the GitHub CLI
   (`gh auth login`) or SSH keys.

## Access model

- This is a single-maintainer repository; contributors work via pull
  requests from forks.
- CI workflows run with the default `GITHUB_TOKEN`, which has no
  write access beyond the run itself.
