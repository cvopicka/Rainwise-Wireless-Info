# Git setup: public repo, private server, private files

How this project's files are stored and backed up: what goes to GitHub, what stays on the private Gitea server, how the gitignored private files are tracked, and the commands for everyday use and for setting up a new computer. The private server's address is in `CLAUDE.local.md`; this page uses placeholders.

## The picture

```mermaid
flowchart LR
  subgraph PC["Project folder on the PC"]
    pub["Public files<br/>(code, docs)"]
    priv["Private files<br/>(gitignored)"]
    g1[(".git<br/>public history")]
    g2[(".git-private<br/>private history")]
    pub --- g1
    priv --- g2
  end
  g1 -- "git push gitea main<br/>(after every commit)" --> GI["Gitea: Code/Rainwise-Wireless-Info<br/>(private server, full history)"]
  g1 -- "git push origin main<br/>(only when the owner decides)" --> GH["GitHub: Rainwise-Wireless-Info<br/>(public)"]
  g2 -- "./private-git sync" --> GP["Gitea: Rainwise-Wireless-Private<br/>(private server)"]
  GI -. "planned: NAS deploys from the nas branch" .-> NAS["NAS logger"]
```

One folder, two separate git databases:

| | Public repo | Private-files repo |
| --- | --- | --- |
| Database | `.git` | `.git-private` |
| Tracks | Code, docs, diagrams, captures | Only the files `.gitignore` keeps out of the public repo |
| Remotes | `gitea` (private server) and `origin` (GitHub) | `origin` (private server) |
| Command | `git ...` | `./private-git ...` |

## Why it's set up this way

- **GitHub is public.** Anything pushed there can be copied or indexed, even if deleted later. So the location, IP addresses, radio network ID, firmware command key and photos (backgrounds show the property) must never reach it. `.gitignore` keeps them out of the public repo ([Git – gitignore][gitignore]).
- **But gitignored files have no history or backup.** If the PC's disk died, `CLAUDE.local.md` or the firmware key would be gone. The private-files repo fixes that, on a server only you can reach.
- **Gitea gets everything first.** It's on your own network, so pushing after every commit costs nothing and gives an off-PC backup right away. GitHub is pushed only when you choose to publish.
- **Gitea is also the deploy source** (planned, see [below](#planned-nas-deploy-from-the-nas-branch)): the NAS pulls updates from it, with no internet access or GitHub token needed.

## Remotes on the public repo

A *remote* is a named address of another copy of the repository ([Git – git remote][git-remote]). This repo has two:

```
git remote -v
gitea   ssh://git@<gitea-host>:<ssh-port>/Code/Rainwise-Wireless-Info.git
origin  git@github.com:<github-user>/Rainwise-Wireless-Info.git
```

Which one a plain `git push` uses is set per branch. This repo is set so that **`git push` goes to Gitea**, and GitHub always takes the full command:

| Command | Goes to |
| --- | --- |
| **`git save`** | **The everyday one:** `git push` (public repo to Gitea), then `./private-git push` (private files to Gitea). Stops at the first failure. Never touches GitHub |
| `git push` | Gitea (private): the public repo only |
| `git push origin main` | GitHub (public): only when you decide to publish; run the [privacy check](#before-publishing-to-github) first |
| `git pull` | GitHub (the branch's upstream); `git pull gitea main` reads Gitea |

`git save` is a repo-local git alias: `git config alias.save '!git push && ./private-git push'` (the `!` makes git run it as a shell command, from the repo's top folder ([Git – git config, `alias.*`][git-config])). The other setting is `git config branch.main.pushRemote gitea` ([Git – git config, `branch.<name>.pushRemote`][git-config]). Without it, a plain `git push` would go to the branch's upstream, `origin` (GitHub). Either way **a push can't leak the private files**: they aren't in this database at all (see [the private-files repo](#the-private-files-repo)). The risk is a private value committed *into* the public repo, which the next section guards against.

Claude commits but never pushes; it tells you what to push.

The address uses `ssh://` with a port because Gitea's SSH server listens on a non-standard port; the `user@host:path` short form can't carry a port ([Git – git clone, "GIT URLS"][git-urls]). SSH access uses the key in `~/.ssh` that's registered on your Gitea account (Gitea: avatar → Settings → SSH / GPG Keys ([Gitea – SSH keys][gitea-ssh])).

## Secret scan at every commit (gitleaks)

A **pre-commit hook** is a script git runs before it creates each commit; if the script fails, there is no commit ([Git – githooks][githooks]). This repo's hook, `.githooks/pre-commit`, runs three checks on the changes being committed (staged changes only), the same setup as the owner's other repos:

| Check | Catches | Where its rules are |
| --- | --- | --- |
| 1. gitleaks, default rules | API keys, tokens, passwords, private keys (hundreds of known formats) ([gitleaks][gitleaks]) | `.gitleaks.toml` (tracked) |
| 2. gitleaks, personal rules | Email addresses, home-folder paths (`/home/<name>/`), private and VPN IP addresses (10.x, 172.16-31.x, 192.168.x, 100.64-127.x), internal hostnames (`.local`, `.lan`, ...) | `.gitleaks-personal.toml` (tracked) |
| 3. Private patterns | This owner's own values: location, elevation, radio IDs, server names and ports | `.git/info/private-patterns` (**never tracked**: one value per line, inside `.git`, so git can't commit it) |

Checks 1 and 2 are separate gitleaks runs because gitleaks' default allowlist hides some personal-path matches when they are combined. Check 3 exists because a list of your real values can't be in a tracked file without publishing them. The list mirrors the values in `CLAUDE.local.md` (which keeps a copy, so it's backed up by the private-files repo).

**Turned on with** `git config core.hooksPath .githooks` (git looks for hooks in that tracked folder instead of `.git/hooks`, so the hook itself is versioned) ([Git – git config, `core.hooksPath`][git-config]). Needs gitleaks 8.25 or newer; if gitleaks is missing, the hook blocks the commit rather than skip the check.

**If a commit is blocked:**

1. Read the message: gitleaks names the rule, file and line (with the value redacted); check 3 says a private pattern matched.
2. If it's real: remove the value from the file (move it to `CLAUDE.local.md` or another gitignored file), `git add` the file again, commit again.
3. If it's a false alarm (an example address, a file name that looks like a hostname): add a narrow allowlist entry to `.gitleaks-personal.toml` (see `docker-compose.local` there for an example), or use a documentation placeholder instead: `192.0.2.x` is reserved for examples and is never a real device ([RFC 5737][rfc5737]); `example.com` for names ([RFC 2606][rfc2606]).
4. **Never** `git commit --no-verify`: it skips the hook, which is the whole protection.

**Scan the full history** (every commit ever made, not just the next one), e.g. before publishing:

```
gitleaks git . --config .gitleaks.toml --redact
gitleaks git . --config .gitleaks-personal.toml --redact
```

First run, 2026-11-28: no secrets; the only personal-rule hits were the old placeholder addresses `192.168.1.x`, since replaced with `192.0.2.10`. The real IP-100 address appears nowhere in history.

### Before publishing to GitHub

The hook checks each commit as it's made. Before `git push origin main`, also check what GitHub doesn't have yet, including commit messages (the hook doesn't see those):

```
git fetch origin
git log -p origin/main..main | grep -i -F -f .git/info/private-patterns
git log --format=%B origin/main..main | grep -i -F -f .git/info/private-patterns
```

No output means nothing private is in the commits about to be published. A value that reached a commit stays in history even after the file is fixed, so it has to be caught before pushing.

## The private-files repo

### How it works

Normally a git repository's database (`.git`) sits inside the folder it tracks. Git can also keep the database somewhere else and be told where the files are, with `--git-dir` and `--work-tree` ([Git – git, "--git-dir" and "--work-tree"][git-dirs]). The private-files repo uses that: its database is `.git-private`, its *work tree* is this same project folder, so it sees exactly the same files as the public repo. Two settings make it behave:

- **`status.showUntrackedFiles = no`**: without it, every public file would show as "untracked" in the private repo ([Git – git config][git-config]). The private repo only tracks files you add on purpose.
- **Files are added with `-f`**: they're listed in `.gitignore` (that's the point), and git refuses ignored files unless forced.

And `.gitignore` lists `/.git-private/`, so the public repo never sees the private database.

This is the same method many people use to keep their home-folder settings ("dotfiles") in git ([Atlassian – The best way to store your dotfiles: a bare Git repository][dotfiles]). It was chosen over the alternatives because:

| Alternative | Why not |
| --- | --- |
| Copy the private files into a second folder and commit there | Copies drift out of date; you'd have to remember to copy |
| A git submodule | The private files are scattered (root, `lora/`, `rainwise/`, `photos/`), not in one folder, and submodules are fiddly |
| Encrypt them inside the public repo (git-crypt) | Encrypted secrets on GitHub still leak if the key ever does; and photos would bloat the public history |

### The `private-git` script

`./private-git` (in the project root, tracked in the public repo; it contains no private values) is a one-line wrapper: it runs `git --git-dir=.git-private --work-tree=<project folder>` with whatever you type after it. Plus one shortcut:

| Command | What it does |
| --- | --- |
| `./private-git sync` | Stages changes to the private files already tracked, commits them as "private files YYYY-MM-DD" if anything changed, and pushes to the private server |
| `./private-git status` | What changed in the private files |
| `./private-git log --oneline` | History of the private files |
| `./private-git ls-files` | Which files the private repo tracks |
| `./private-git add -f <file>` | Start tracking a new private file (then `sync`) |
| `./private-git diff` | What changed, line by line |

### What it tracks (2026-11-26)

| File | What |
| --- | --- |
| `CLAUDE.local.md` | Private notes: location, elevation, IPs, radio IDs, server addresses |
| `XBeeModInfo.md` | Original XBee notes |
| `lora/rainwise_lora/local_config.h` | Firmware station ID and remote-command key |
| `rainwise/docker-compose.local.yml` | The NAS compose file with real values |
| `photos/` | Station and parts photos |
| `ports/` | Serial-port shortcuts (symlinks to `/dev/serial/by-id/...`) |
| `Rainwise MK3-LR data stream - Claude.pdf` | Early project chat export |

Not tracked, on purpose: `Tools/` (the 686 MB XCTU installer, downloadable again), `*.db` / `*.csv` (bench and test data), build output (`lora/.pio/`, `__pycache__/`), generated STLs.

### Adding a new private file

1. Add its name to `.gitignore` and commit that (public repo), so it never gets into the public repo.
2. `./private-git add -f <file>`
3. `./private-git sync`

## Setting up on a new computer (or restoring after a disk failure)

1. Clone the public repo from the private server (it has the newest commits):

   ```
   git clone ssh://git@<gitea-host>:<ssh-port>/Code/Rainwise-Wireless-Info.git
   cd Rainwise-Wireless-Info
   git remote rename origin gitea
   git remote add origin git@github.com:<github-user>/Rainwise-Wireless-Info.git
   ```

2. Clone the private-files database into `.git-private` and point it at this folder:

   ```
   git clone --bare ssh://git@<gitea-host>:<ssh-port>/<gitea-user>/Rainwise-Wireless-Private.git .git-private
   git --git-dir=.git-private config core.bare false
   git --git-dir=.git-private config core.worktree "$PWD"
   git --git-dir=.git-private config status.showUntrackedFiles no
   ```

3. Put the private files back in place:

   ```
   ./private-git checkout HEAD -- .
   ```

   This writes only the files the private repo tracks; the public files aren't touched.

4. Turn on the commit check and the push setting, and recreate the private patterns (the list is in `CLAUDE.local.md`, restored in step 3):

   ```
   git config core.hooksPath .githooks
   git config branch.main.pushRemote gitea
   git config alias.save '!git push && ./private-git push'
   ```

   then copy the pattern list from `CLAUDE.local.md` into `.git/info/private-patterns`, one value per line. Install gitleaks 8.25 or newer ([gitleaks releases][gitleaks-rel]; verify the download's checksum against the release's checksums file).

5. The `ports/` symlinks point at board serial numbers under `/dev/serial/by-id/`; they work on any Linux PC with the same boards plugged in.

**If the project folder moves** on the same computer, update the stored path: `git --git-dir=.git-private config core.worktree "$PWD"` from the new location.

## Planned: NAS deploy from the `nas` branch

Approved 2026-11-26, not built yet; this section will be completed when it is. The NAS logger (`rainwise/rainwise_service.py`) will update itself from Gitea:

- **The trigger is a branch.** Commits to `main` don't touch the live logger. To deploy, move the `nas` branch to the commit you want: `git push gitea main:nas` (the `<source>:<destination>` form pushes your `main` into the server's `nas` branch ([Git – git push, refspec][git-push])). To roll back, push an older commit: `git push gitea <commit>:nas --force`.
- **The NAS checks hourly** (cron job), and the same script can be run by hand for an immediate update. It fetches `nas`, and only if it changed: checks the new script compiles (`python -m py_compile`), copies it into the app folder, restarts the app and logs which commit is live. A script that doesn't compile is never installed.
- **Read-only access.** Each NAS gets its own Gitea *deploy key* that can read this one repo and nothing else ([Gitea – deploy keys][gitea-deploy]).
- **Private settings stay out of git.** The compose values live in the TrueNAS app config, as now.
- **Firmware is not deployed automatically**: flashing stays a deliberate step at the PC.
- **The old site's Synology** can use the same script with DSM's Task Scheduler, possibly with its own branch.

## References

- [Git – gitignore][gitignore]: how ignored files work and the pattern syntax.
- [Git – git remote][git-remote]: named remotes.
- [Git – git clone, "GIT URLS"][git-urls]: the `ssh://user@host:port/path` form.
- [Git – git (options `--git-dir`, `--work-tree`)][git-dirs]: running git with the database and the files in different places.
- [Git – git config][git-config]: `core.worktree`, `core.bare`, `status.showUntrackedFiles`.
- [Git – git push][git-push]: refspecs (`main:nas`).
- [Git – githooks][githooks]: what a pre-commit hook is and when it runs.
- [gitleaks][gitleaks] and [gitleaks releases][gitleaks-rel]: the secret scanner, its rules and config format.
- [RFC 5737][rfc5737] and [RFC 2606][rfc2606]: addresses and names reserved for documentation (`192.0.2.x`, `example.com`).
- [Atlassian – The best way to store your dotfiles: a bare Git repository][dotfiles]: the same separate-database method, step by step.
- [Gitea – SSH keys][gitea-ssh] and [Gitea – deploy keys][gitea-deploy]: account keys and read-only per-machine keys (**verify** the page paths for your Gitea version).

[gitignore]: https://git-scm.com/docs/gitignore
[git-remote]: https://git-scm.com/docs/git-remote
[git-urls]: https://git-scm.com/docs/git-clone#_git_urls
[git-dirs]: https://git-scm.com/docs/git#Documentation/git.txt---git-dirltpathgt
[git-config]: https://git-scm.com/docs/git-config
[git-push]: https://git-scm.com/docs/git-push
[dotfiles]: https://www.atlassian.com/git/tutorials/dotfiles
[githooks]: https://git-scm.com/docs/githooks
[gitleaks]: https://github.com/gitleaks/gitleaks
[gitleaks-rel]: https://github.com/gitleaks/gitleaks/releases
[rfc5737]: https://www.rfc-editor.org/rfc/rfc5737
[rfc2606]: https://www.rfc-editor.org/rfc/rfc2606
[gitea-ssh]: https://docs.gitea.com/usage/authentication
[gitea-deploy]: https://docs.gitea.com/usage/deploy-keys
