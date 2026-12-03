# forgejo-tools

Small, dependency-light Bash scripts for running a self-hosted [Forgejo](https://forgejo.org) instance:
create repos from a template with everything pre-configured, and bulk export / protect / delete repos in an organisation.

| Script | What it does |
|---|---|
| `new-repo.sh` | Creates an org repo from a template: merged `.gitignore`, fixed README, optional admin collaborator, Actions secrets and variables, branch protection, optional DefectDojo asset |
| `export-repos.sh` | Writes all repo names of an org to a text file, one per line |
| `protect-repos.sh` | Marks the repos listed in a file as "protected" (a repo topic) |
| `delete-repos.sh` | Deletes the repos listed in a file, skipping protected ones. Dry run by default |
| `install.sh` | Symlinks the scripts into `~/.local/bin` so they work from anywhere |

## Requirements

`bash` 4+, `curl`, `jq`, `awk`, `base64`, `readlink -f` (Linux, or macOS 12.3+), and a Forgejo instance with API access.

## Setup

```bash
git clone <this repo> && cd forgejo-tools
cp env.example .env
chmod 600 .env          # it holds tokens; .env is already in .gitignore
$EDITOR .env
./install.sh            # optional: puts the commands on your PATH
```

`install.sh` creates symlinks (`new-repo`, `export-repos`, ...) in `~/.local/bin`; the scripts stay in this folder, so edits are live.
Use `BIN_DIR=~/bin ./install.sh` for another directory, `./install.sh list` to inspect and `./install.sh uninstall` to remove.
It never overwrites existing files. The scripts always read `.env` from this folder, whichever directory you run them from;
point them at another file with `ENV_FILE=/path/to/file`.

### Forgejo token

Create a personal access token on a dedicated account (for example `repo-provisioner`) under *Settings → Applications*.
Scopes: `write:organization`, `write:repository`, `write:user` (only for what you use). Deleting repos requires an account
that owns the org or is an instance admin. Put it in `FORGEJO_API_TOKEN`.

## Usage

All scripts take `key=value` arguments, override `.env` values, and print help with `help`.

### new-repo.sh

```bash
new-repo.sh repo=billing-api
new-repo.sh org=platform repo=billing-api owner=alice gitignore=python,go
new-repo.sh repo=billing-api gitignore=          # base .gitignore only
```

What happens, in order: preflight checks → repo generated from `TEMPLATE` → Actions enabled → `.gitignore` merged →
README written → optional collaborator → secrets and variables → optional DefectDojo asset → branch protection.

Details worth knowing:

- **`.gitignore`**: lives *inside the template repo* as `.gitignores/<name>.gitignore`. `base.gitignore` is always included,
  then one file per name in `gitignore=`. Starter files are in [`template-gitignores/`](template-gitignores/); copy them into your template repo.
- **README**: always written from `README` in `.env` (or the built-in default). The template's README is never kept.
- **Secrets and variables**: the names listed in `SECRETS` / `VARIABLES` are read from `.env` and set on the new repo. Forgejo
  reserves names starting with `gitea`, `forgejo` or `github`, and org-level secrets are not inherited by repos, hence the per-repo setup.
- **Branch protection**: pushes to the default branch are blocked, status checks come from `CHECKS`, approvals from `REQUIRED_APPROVALS`.
  Set `PROTECT_BRANCH=false` to skip.
- **DefectDojo**: skipped unless `DD_ADMIN_TOKEN` is set.

### export-repos.sh

```bash
export-repos org=platform file=platform-repos.txt   # default file: repos-<org>.txt
```

### protect-repos.sh

```bash
protect-repos file=keep.txt                # add the topic "protected" (PROTECT_TOPIC in .env)
protect-repos file=keep.txt mode=remove    # take it off again
```

Forgejo has no native "undeletable" flag, so this is a convention: only `delete-repos.sh` respects it.
Anyone with admin rights on the repo can still delete it in the web UI.

### delete-repos.sh

```bash
delete-repos file=old.txt                  # dry run: shows what would be deleted, skipped and not found
delete-repos file=old.txt apply=yes        # asks you to type the org name, then deletes
delete-repos file=old.txt apply=yes force=yes   # no prompt (for non-interactive use)
```

**Deletion is permanent.** Always read the dry run first. The list files accept one name per line, with `#` comments and blank lines.

## Layout

```
new-repo.sh  export-repos.sh  protect-repos.sh  delete-repos.sh   the commands
forgejo-lib.sh                                                    shared helpers (not a command)
install.sh                                                        PATH installer
env.example                                                       config template -> .env
template-gitignores/                                              starter .gitignore files for your template repo
```

## Security notes

- `.env` holds API tokens. Keep it `chmod 600` and out of git (it is in `.gitignore`); revoke any token you ever pasted somewhere public.
- Give the token the least privilege that works, on a dedicated account.
- `DD_ADMIN_TOKEN` is only used while creating a DefectDojo asset and is never written to the new repo.

## Status

Tested against a mock Forgejo API. Not verified against every Forgejo/DefectDojo version: the branch-protection payload
and the DefectDojo "authorized users" call in particular may need adjusting for your version. Failures are reported with the HTTP status and body.

## License

Add a `LICENSE` file of your choice before publishing (for example MIT).
