# Sharmory — Function Reference

All functions are available in Bash, Zsh, and PowerShell. Sorted alphabetically.

---

| Function | Description | Usage |
|---|---|---|
| `ai` | Prompt local Ollama or OpenAI/Gemini API (supports pipes) | `ai <prompt>` |
| `alias-list` | List user-defined aliases in a neat table | `alias-list [pattern]` |
| `apidiff` | Diff two JSON API responses | `apidiff <a> <b>` |
| `apihit` | GET a URL, pretty-print JSON, show timing | `apihit <url> [curl-args...]` |
| `apimock` | Spin up a local mock JSON API server | `apimock <file.json> [port]` |
| `apiwatch` | Poll an endpoint and log status + time | `apiwatch <url> [interval]` |
| `awslogs` | Follow CloudWatch logs for a log group | `awslogs <log-group>` |
| `awsprofile` | Switch or list AWS_PROFILE from ~/.aws/config | `awsprofile [profile]` |
| `awswho` | Show current AWS caller identity and active profile | `awswho` |
| `b64d` | Base64-decode text | `b64d <base64-text>` |
| `b64e` | Base64-encode text | `b64e <text>` |
| `bak` | Timestamped backup copy of a file | `bak <file>` |
| `basec` | Convert a number between bases | `basec <number>` |
| `bench` | Time N runs of a command | `bench <runs> <command...>` |
| `branchage` | Local branches sorted by last commit date | `branchage` |
| `branchclean` | Delete local branches already merged | `branchclean` |
| `calc` | Command-line calculator | `calc <expression>` |
| `catn` | Print file contents with line numbers | `catn <file>` |
| `certcheck` | TLS certificate expiry for a domain | `certcheck <domain>` |
| `cheat` | tldr or man for a command | `cheat <command>` |
| `cidr` | Subnet / CIDR calculator (network, broadcast, range, hosts) | `cidr <ip/prefix>` |
| `clip` | Copy stdin or a file to the clipboard | `clip [file]` |
| `clipcopy` | Copy a file contents to the clipboard | `clipcopy <file>` |
| `codestats` | Line count statistics grouped by file extension | `codestats [dir]` |
| `colorconv` | Convert hex color to RGB or RGB to hex | `colorconv <#rrggbb \| r g b>` |
| `compress` | Compress a file or directory | `compress <output> <path>` |
| `corscheck` | Check CORS response headers for a URL | `corscheck <url> [origin]` |
| `covreport` | Go tests with HTML coverage report | `covreport` |
| `cpu` | Snapshot of CPU/process activity | `cpu` |
| `cpuwatch` | Live CPU load monitor | `cpuwatch [interval-seconds]` |
| `cronadd` | Append a new cron job | `cronadd "<schedule>" "<command>"` |
| `cronedit` | Open crontab in editor | `cronedit` |
| `cronhuman` | Translate cron expression to English | `cronhuman "<schedule>"` |
| `cronlist` | List crontab entries | `cronlist` |
| `cronnext` | Show next N run times for a cron expression | `cronnext "<schedule>" [count]` |
| `cronrm` | Fuzzy-remove a cron job | `cronrm` |
| `csvview` | Pretty-print a CSV file as an aligned terminal table | `csvview <file.csv>` |
| `curltime` | Detailed HTTP timing breakdown | `curltime <url>` |
| `cwd` | Copy the working directory path to the clipboard | `cwd` |
| `dbforward` | Port-forward to a picked k8s service | `dbforward <local-port> <remote-port>` |
| `dbuild` | Build an image tagged from the directory name | `dbuild [tag]` |
| `dcdown` | Tear down docker-compose services | `dcdown` |
| `dclean` | Prune unused Docker data | `dclean` |
| `dcup` | Bring up docker-compose services | `dcup` |
| `denv` | Print a container environment | `denv <container>` |
| `devclean` | Clean heavy dev caches (node_modules, pycache, docker, pkg) | `devclean` |
| `dhealth` | Health status of all containers | `dhealth` |
| `diffdir` | Recursively diff two directories | `diffdir <dir-a> <dir-b>` |
| `diffjson` | Semantic diff of two JSON files | `diffjson <file-a> <file-b>` |
| `dimages` | Fuzzy-pick an image to run, inspect, or delete | `dimages` |
| `diskusage` | Disk usage via ncdu or df/du | `diskusage [path]` |
| `dnscheck` | A, CNAME, and MX records | `dnscheck <domain>` |
| `dnsprop` | Compare DNS A records across 1.1.1.1, 8.8.8.8, and 9.9.9.9 | `dnsprop <domain>` |
| `dockerclean-images` | Remove dangling Docker images | `dockerclean-images` |
| `dockerlogs` | Tail container logs with timestamps | `dockerlogs <container>` |
| `dockernuke` | Force stop and remove a container | `dockernuke <container>` |
| `dockersizes` | Human-readable local image sizes | `dockersizes` |
| `dotenv-check` | Lint a .env file | `dotenv-check [file]` |
| `dports` | Published port mappings for all containers | `dports` |
| `dsh` | Shell into a running container | `dsh` |
| `dstats` | One-shot container resource usage snapshot | `dstats` |
| `duh` | Disk usage of items in the current directory | `duh` |
| `dupfind` | Find duplicate files by hash | `dupfind [dir]` |
| `dvols` | Human-readable sizes of Docker volumes | `dvols` |
| `ec2ls` | List EC2 instances in a compact table | `ec2ls` |
| `ec2start` | Start EC2 instance(s) by ID or fzf picker | `ec2start [instance-id...]` |
| `ec2stop` | Stop EC2 instance(s) by ID or fzf picker | `ec2stop [instance-id...]` |
| `emptydirs` | Find and optionally remove empty directories | `emptydirs [dir]` |
| `envdiff` | Diff two .env files by key | `envdiff <file1> <file2>` |
| `envexport` | Print export statements from a .env file | `envexport [file]` |
| `envgen` | Generate .env.example from .env | `envgen [src] [out]` |
| `envload` | Load a .env file into the shell | `envload [file]` |
| `envmask` | Print .env with secret values masked | `envmask [file]` |
| `envrequire` | Assert required env vars are set | `envrequire VAR1 VAR2 ...` |
| `envswitch` | Load a named env profile | `envswitch [profile-name]` |
| `envsync` | Compare .env against .env.example | `envsync [env] [example]` |
| `epoch` | Unix epoch and human datetime | `epoch [epoch\|date]` |
| `extract` | Extract an archive by extension | `extract <archive-file>` |
| `fcd` | Fuzzy cd into a subdirectory | `fcd` |
| `ffind` | Find files by name or search contents | `ffind <text> \| ffind -f <filename>` |
| `findbig` | Find files above a given size | `findbig [size] [dir]` |
| `findreplace` | Safe find and replace across text files with preview | `findreplace <find> <replace> [dir]` |
| `fkill` | Fuzzy-pick a process and kill it | `fkill` |
| `flushdns` | Flush the local DNS cache | `flushdns` |
| `ftext` | Fuzzy-search file contents and open in editor | `ftext` |
| `gacp` | Add, commit, and push | `gacp <commit message>` |
| `gai` | Shortcut for gcommit-ai | `gai` |
| `gcamend` | Amend last commit message without touching stage | `gcamend <new message>` |
| `gcleanup` | Prune remotes, delete merged branches, tidy Go | `gcleanup` |
| `gclone` | Clone a repo and cd into it | `gclone <repo-url> [dir]` |
| `gcommit-ai` | Generate a conventional commit message from staged diff | `gcommit-ai` |
| `gdiffstage` | Show what is currently staged | `gdiffstage` |
| `gemclean` | Uninstall old/duplicate gem versions | `gemclean` |
| `genssh` | Generate an ed25519 SSH keypair | `genssh <key-name> [email]` |
| `genuuid` | Random UUID v4 | `genuuid` |
| `ghchecks` | Check or watch GitHub Actions CI status for current branch | `ghchecks [--watch]` |
| `ghissues` | Fuzzy-pick an open GitHub issue and create a branch | `ghissues` |
| `ghpr` | Create a GitHub Pull Request for the current branch | `ghpr [--fill]` |
| `gitarchive` | Archive HEAD into a zip/tar/tar.gz (ext = format, default zip) | `gitarchive <name[.ext]>` |
| `gitbranch-rename` | Rename a branch locally and on the remote | `gitbranch-rename <old> <new>` |
| `gitconflicts` | List unresolved merge conflict files | `gitconflicts` |
| `gitcontributors` | Commit counts by author | `gitcontributors` |
| `gitignore` | Append a gitignore.io template | `gitignore <lang1,lang2,...>` |
| `gitlog-graph` | Pretty one-line graph log | `gitlog-graph` |
| `gitlog-today` | Your commits since midnight | `gitlog-today` |
| `gitprune` | Delete local branches whose remotes are gone | `gitprune` |
| `gitsize` | Size of the .git directory | `gitsize` |
| `gitundo` | Undo last commit, keep changes staged | `gitundo` |
| `gl-pipelines` | List recent GitLab CI pipelines for a project | `gl-pipelines [project-id]` |
| `gl-trigger` | Trigger a GitLab CI pipeline on a branch/ref | `gl-trigger <ref> [project-id]` |
| `gobench` | Run Go benchmarks with memory stats | `gobench [pattern]` |
| `gobuild` | Build a Go binary from the current module | `gobuild [output]` |
| `goclean` | gofmt, vet, and mod tidy | `goclean` |
| `gocover-func` | Coverage breakdown per function | `gocover-func` |
| `goenv` | Show Go environment variables | `goenv` |
| `goimpl` | Show go doc (or guru implements) for a type | `goimpl <TypeName>` |
| `golist` | List all packages in the module | `golist` |
| `gomod-name` | Print the module name from go.mod | `gomod-name` |
| `gomodwhy` | Why a module is in the Go graph | `gomodwhy <module-path>` |
| `gonew` | Scaffold a minimal Go module | `gonew <module-path>` |
| `gopen` | Open the origin remote in a browser | `gopen` |
| `gorace` | Run Go tests with the race detector | `gorace [./...]` |
| `gotest` | Run go test -v | `gotest [./...]` |
| `goupdate` | Upgrade Go module dependencies | `goupdate` |
| `goversion` | Go version and key paths | `goversion` |
| `govscan` | Scan dependencies for vulnerabilities | `govscan` |
| `gowatch` | Re-run Go tests on save | `gowatch` |
| `goxbuild` | Cross-compile a Go binary | `goxbuild <GOOS> <GOARCH> [output]` |
| `gpr` | Open PR creation page for current branch | `gpr` |
| `gradlesize` | Size of the local Gradle cache | `gradlesize` |
| `grebase` | Interactive rebase N commits | `grebase [n]` |
| `grecentbranch` | Recently checked-out branches from reflog | `grecentbranch [n]` |
| `greview` | Open the last open PR for the current branch | `greview` |
| `gstash` | Interactive stash picker | `gstash` |
| `gstats` | Per-author commit counts and lines changed | `gstats [--since <date>]` |
| `gswitch` | Fuzzy-switch git branch | `gswitch` |
| `gtag` | Create an annotated git tag and push to origin | `gtag <tag> [message]` |
| `gtoday` | Today commits with shortstat and net diff summary since midnight | `gtoday` |
| `gunwip` | Undo the last gwip commit | `gunwip` |
| `gwip` | Checkpoint commit of uncommitted work | `gwip` |
| `hashfile` | MD5, SHA1, and SHA256 of a file | `hashfile <file>` |
| `headers` | HTTP response headers | `headers <url>` |
| `hist` | Fuzzy-search shell history and paste selection | `hist` |
| `httpstatus` | HTTP status code for a URL | `httpstatus <url>` |
| `ipinfo` | IP geolocation and ASN via ipinfo.io | `ipinfo [ip]` |
| `jarinfo` | Inspect a jar manifest and contents | `jarinfo <path-to-jar>` |
| `javaver` | Fuzzy-pick and switch JAVA_HOME | `javaver` |
| `jenk-build` | Trigger a Jenkins job build | `jenk-build <job-name>` |
| `jenk-crumb` | Jenkins CSRF crumb | `jenk-crumb` |
| `jenk-jobs` | List Jenkins job names | `jenk-jobs` |
| `jenk-logs` | Console log of the last Jenkins build | `jenk-logs <job-name>` |
| `jlogs` | Follow logs for a system service | `jlogs <service>` |
| `json2yaml` | Convert a JSON file to YAML | `json2yaml <file.json>` |
| `jsonpp` | Pretty-print a JSON file | `jsonpp <file>` |
| `jwtdecode` | Decode a JWT header and payload | `jwtdecode <token>` |
| `jwtexpire` | Show human-readable time remaining for a JWT | `jwtexpire <token>` |
| `k8sctx` | Switch kubectl context and namespace | `k8sctx` |
| `kcp` | Copy a file to/from a picked pod | `kcp <local-path> <pod-path>` |
| `kdel` | Force-delete a picked stuck pod | `kdel` |
| `kdesc` | Describe a picked pod | `kdesc` |
| `kevents` | Namespace events, most recent last | `kevents` |
| `kexec` | Exec a shell into a picked pod | `kexec` |
| `killdev` | Kill common dev server ports (3000, 3001, 5173, 8000, 8080) | `killdev [extra-ports...]` |
| `killport` | Kill whatever is listening on a port | `killport <port> [port ...]` |
| `klogs` | Stream logs from a picked pod | `klogs` |
| `kns` | Set the current kubectl namespace | `kns <namespace>` |
| `kport` | Port-forward to a pod | `kport <local-port> <pod> <remote-port>` |
| `krestart` | Rollout-restart a picked deployment | `krestart` |
| `kscale` | Scale a picked deployment | `kscale <replicas>` |
| `ksecret` | Decode and print a picked secret | `ksecret` |
| `ktop` | Pods by CPU or memory | `ktop [cpu\|memory]` |
| `licensegen` | Generate a LICENSE file | `licensegen <mit\|apache2> [author] [year]` |
| `localip` | Local network IP address | `localip` |
| `lsd` | List directory (eza if present) | `lsd` |
| `lst` | List files modified within a time window | `lst <duration>` |
| `m2size` | Size of the local Maven repository cache | `m2size` |
| `mem` | Physical memory usage | `mem` |
| `memwatch` | Live memory usage monitor | `memwatch [interval-seconds]` |
| `mkcd` | Make a directory and cd into it | `mkcd <dir>` |
| `mkproject` | Scaffold a project directory | `mkproject <name> [go\|node\|python]` |
| `mktemplate` | Create project from a user template | `mktemplate <template> <project>` |
| `mkvite` | Scaffold a Vite+React app | `mkvite <app-name> [template]` |
| `mkviteapi` | Scaffold a companion API folder | `mkviteapi [name] [--fastify]` |
| `mvntree` | Maven dependency tree | `mvntree` |
| `myc` | Connect to MySQL (MYSQL_* env vars) | `myc` |
| `myip` | Public-facing IP address | `myip` |
| `nodeinfo` | Summary of the current Node project | `nodeinfo` |
| `noderepl` | Node REPL with project node_modules on path | `noderepl` |
| `nodeversion` | Node.js, npm, yarn, and pnpm versions | `nodeversion` |
| `note` | Append or view notes in ~/notes | `note <text\|today\|list\|search <text>>` |
| `now` | Current date and time | `now` |
| `npmaudit` | Run npm audit | `npmaudit` |
| `npmclean` | Delete node_modules + lockfile and reinstall (npm/yarn/pnpm) | `npmclean` |
| `npmdedup` | Deduplicate the npm dependency tree | `npmdedup` |
| `npmglobal` | List global npm packages | `npmglobal` |
| `npmlink` | Link this package globally or into a project | `npmlink [target-dir]` |
| `npmoutdated` | Show outdated npm dependencies | `npmoutdated` |
| `npmscripts` | List package.json scripts | `npmscripts` |
| `npmsize` | Size of node_modules | `npmsize` |
| `npmwatch` | Watch files and re-run an npm script | `npmwatch [script]` |
| `npxrun` | Run a package with npx | `npxrun <package> [args...]` |
| `nvmuse` | Switch Node version via nvm or fnm | `nvmuse <version>` |
| `ollamals` | List running Ollama models and VRAM usage | `ollamals` |
| `ollamastop` | Unload/stop a running Ollama model | `ollamastop [model]` |
| `openapipp` | Validate and lint an OpenAPI spec | `openapipp <spec-file>` |
| `openat` | Open editor at a file and line | `openat <file>[:<line>]` |
| `openports` | Listening ports flagged by exposure | `openports` |
| `passgen` | Random base64 password | `passgen [bytes]` |
| `pathclean` | Deduplicate and clean non-existent directories from PATH | `pathclean` |
| `permsof` | Show file permissions by owner/group/other | `permsof <file>` |
| `pgc` | Connect to Postgres (PG* env vars) | `pgc` |
| `pgdump` | Dump a Postgres database to a .sql file | `pgdump <database>` |
| `pidtree` | Process tree for a PID | `pidtree <pid>` |
| `pingcheck` | Five pings with a short summary | `pingcheck <host>` |
| `pipinstall` | pip install -r requirements.txt | `pipinstall` |
| `ports` | Listening TCP/UDP ports | `ports` |
| `portscan` | Scan a TCP port range (pure /dev/tcp) | `portscan <host> <start> [end]` |
| `portwho` | Process listening on a TCP port | `portwho <port>` |
| `prdiff` | Diff current branch against a base | `prdiff [base-branch]` |
| `proxy` | Toggle http(s)_proxy env vars | `proxy <on [host:port]\|off\|status>` |
| `pubkey` | Print SSH public keys | `pubkey` |
| `pycheck` | Lint with ruff/flake8 and type-check with mypy | `pycheck [path]` |
| `pyclean` | Remove __pycache__ and .pyc files | `pyclean` |
| `pydeps` | List installed pip packages | `pydeps` |
| `pyfreeze` | Write requirements.txt from pip freeze | `pyfreeze` |
| `pyprofile` | Profile a script with cProfile | `pyprofile <script.py> [args...]` |
| `pyrequirements-diff` | Diff pip freeze against requirements.txt | `pyrequirements-diff` |
| `pyrun` | Run a script via the active venv python | `pyrun <script.py> [args...]` |
| `pytest-run` | Run pytest -v | `pytest-run [args...]` |
| `pyupgrade` | Upgrade packages from requirements.txt | `pyupgrade` |
| `pyvenv` | Create .venv and activate (uv if available) | `pyvenv` |
| `pyversion` | Python/pip versions and active venv | `pyversion` |
| `pywatch` | Watch .py files and re-run pytest | `pywatch [test-path]` |
| `qr` | QR code in the terminal | `qr <text>` |
| `randhex` | Generate a random hex secret or API key | `randhex [bytes]` |
| `rboutdated` | List outdated gems from Gemfile.lock | `rboutdated` |
| `rbver` | Fuzzy-pick and switch Ruby version | `rbver` |
| `reactcomp` | Scaffold a React component | `reactcomp <ComponentName> [dir]` |
| `recent` | Most recently modified files | `recent [n]` |
| `redisc` | Connect to Redis (REDIS_* env vars) | `redisc` |
| `retry` | Retry a command with exponential backoff | `retry <max-attempts> <command> [args...]` |
| `rspecf` | Re-run last-failed RSpec examples | `rspecf [args...]` |
| `s3ls` | List S3 buckets or objects under an S3 path | `s3ls [s3://bucket/prefix]` |
| `s3sync` | Sync a local directory with an S3 bucket | `s3sync <src> <dest>` |
| `scpup` | Copy a file or directory to a remote host via scp | `scpup <local-path> <user@host:remote-path>` |
| `serve` | Serve the current directory over HTTP | `serve [port]` |
| `sharmory` | Interactive catalog and dispatcher | `sharmory [list\|help\|run\|doctor]` |
| `sharmory-bench` | Measure Sharmory source time in a clean shell | `sharmory-bench [runs]` |
| `sharmory-doctor` | Environment health check | `sharmory doctor` |
| `sharmory-setup` | Install optional CLI tools (fzf, jq, ...) | `sharmory-setup` |
| `sharmory-update` | Download the latest Sharmory from GitHub | `sharmory-update` |
| `shorten` | Shorten a URL with is.gd | `shorten <url>` |
| `sizeof` | Sizes of subdirectories, largest first | `sizeof [path]` |
| `slugify` | Convert text to a clean URL/branch slug | `slugify <text>` |
| `speed` | Internet speed test (speedtest-cli, fast, or curl fallback) | `speed` |
| `sshconfig` | Host entries from ~/.ssh/config | `sshconfig` |
| `sshcopy` | Copy SSH public key to a remote host | `sshcopy <user@host> [identity-file]` |
| `sshtunnel` | Open a quick SSH local port-forward tunnel | `sshtunnel <local-port> <user@host> <remote-port>` |
| `sslgen` | Generate a self-signed TLS certificate and key for local dev | `sslgen [domain]` |
| `svcrestart` | Restart a system service | `svcrestart <service>` |
| `svcstatus` | Check status of a system service | `svcstatus <service>` |
| `swap` | Atomically swap two filenames | `swap <file-a> <file-b>` |
| `syncdir` | Sync directories with rsync -avz --progress | `syncdir <src> <dest>` |
| `sysinfo` | One-screen system summary | `sysinfo` |
| `tcpcheck` | TCP reachability check | `tcpcheck <host> <port>` |
| `tfa` | Apply Terraform changes | `tfa [args...]` |
| `tfd` | Destroy Terraform-managed infrastructure | `tfd [args...]` |
| `tffmt` | Recursively format and validate Terraform config | `tffmt` |
| `tfi` | Initialize a Terraform working directory | `tfi [args...]` |
| `tfout` | Print Terraform output values | `tfout [name]` |
| `tfp` | Preview Terraform execution plan | `tfp [args...]` |
| `tfws` | Switch Terraform workspace (or fuzzy-pick with fzf) | `tfws [workspace]` |
| `timer` | Countdown timer | `timer <seconds> [label]` |
| `tlscheck` | Full TLS cert chain info for a domain | `tlscheck <domain>` |
| `todo` | Append or list entries in ~/todo.md | `todo [text]` |
| `todogrep` | Find TODO/FIXME/HACK/XXX comments | `todogrep [dir]` |
| `trash` | Move a path to the system trash | `trash <file-or-dir>` |
| `treelist` | Recursive tree listing | `treelist [dir] [depth]` |
| `tscheck` | TypeScript type-check (no emit) | `tscheck` |
| `tunnel` | Open an ngrok tunnel to a local port | `tunnel <port>` |
| `up` | Go up N directory levels | `up [n]` |
| `urldecode` | URL-decode text | `urldecode <text>` |
| `urlencode` | URL-encode text | `urlencode <text>` |
| `venvcreate` | Create and activate ./venv | `venvcreate` |
| `vitebuild` | Production build with bundle size report | `vitebuild` |
| `viteclean` | Wipe node_modules/dist and reinstall | `viteclean` |
| `vitedev` | Start the Vite dev server | `vitedev` |
| `viteenv` | Copy .env.example to .env | `viteenv` |
| `vitelint` | ESLint + Prettier + TypeScript check | `vitelint [--fix]` |
| `watchrun` | Re-run a command when a path changes | `watchrun <path> -- <command...>` |
| `weather` | Weather via wttr.in | `weather [location]` |
| `webhook-dump` | Spin up a local HTTP listener to dump incoming webhooks | `webhook-dump [port]` |
| `worktree` | Fuzzy-manage git worktrees | `worktree <add\|switch\|remove>` |
| `yaml2json` | Convert a YAML file to JSON | `yaml2json <file.yaml>` |
