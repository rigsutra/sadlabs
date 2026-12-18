# Configuration Management with Ansible

> Why it matters: servers configured by hand drift apart and nobody can rebuild them. Describing the desired state in code makes changes reviewable, repeatable and safe to re-run, which is exactly what employers expect from DevOps engineers.

## Concepts

### Desired state and idempotency
- You declare what should be true ("user exists, file has mode 0640, service is running"), not the steps to get there. Ansible compares and changes only what differs.
- Idempotent means running the same playbook twice gives the same result, and the second run reports `changed=0`. A run that always changes something is a bug or a smell.
- Run a playbook twice as a habit. Any task still "changed" on the second run needs a better module or a condition.

### Inventory, groups and variables
- The inventory lists hosts and groups (INI or YAML). `ansible-inventory --list` and `--host NAME` show what Ansible actually sees.
- Variables come from many places. Rough order, low to high: role defaults, inventory group vars, inventory host vars, `group_vars/` and `host_vars/` files, play vars, facts and registered vars, role vars, task vars, extra vars (`-e`, always wins).
- Put overridable values in role `defaults/`; use `-e` for one-off tests.
- `ansible.cfg` is found in this order: `ANSIBLE_CONFIG`, the current directory, `~/.ansible.cfg`, `/etc/ansible/ansible.cfg`. `ansible --version` prints the one in use.
- `connection: local` (`ansible_connection=local`) runs tasks on the control machine itself, handy for labs and for self-configuration.

### Modules vs shell
- A module knows how to check state first (`user`, `file`, `copy`, `lineinfile`, `systemd`, `template`). `shell` and `command` always report "changed" because Ansible cannot know what they did.
- If you must run a command, make it honest with `creates:`/`removes:` or `changed_when`/`failed_when`, and prefer a module whenever one exists (`ansible-doc -l`).
- `lineinfile` with `regexp` replaces a line; without it, a differing value is simply appended.

### Playbooks, tasks and handlers
- A playbook is YAML: a list of plays, each with `hosts`, optional `become`, and an ordered list of `tasks`. YAML indentation is meaning; use spaces only.
- A handler is a task that runs only when notified by a task that reported `changed`, once, at the end of the play. Use them for "reload after config change".
- `become: true` escalates to root with sudo. Use it per play or per task, not for everything.

### Templates and Jinja2
- The `template` module renders a `.j2` file with variables (`{{ var }}`), conditionals and loops (`{% if %}`, `{% for %}`) and writes the result on the target.
- Filters transform values: `{{ name | default('x') }}`, `{{ list | join(',') }}`. An undefined variable is an error, which is good: it exposes typos.

### Roles
- A role packages tasks, handlers, templates, defaults and files in a standard layout (`roles/NAME/{tasks,handlers,templates,defaults,files,vars,meta}/main.yml`). Playbooks then just list roles.
- Roles are how teams share and test configuration; `ansible-galaxy init NAME` creates the skeleton.

### Check mode, diff mode and tags
- `--check` is a dry run (modules that support it report what they would change). `--diff` shows the text changes of files and templates. Combine them before touching production.
- `--tags`, `--skip-tags` and `--limit HOST` narrow a run. `--list-tasks` and `--list-hosts` show what would run. `-v` to `-vvv` adds detail.

### Secrets with Ansible Vault
- `ansible-vault encrypt|decrypt|view|edit|create` protect whole files; `encrypt_string` protects single values. Encrypted content starts with `$ANSIBLE_VAULT;`.
- A vault password comes from a prompt, `--vault-password-file`, or `vault_password_file` in `ansible.cfg`. Keep that file outside the repository, readable by you only (mode 600).
- Encrypting is not enough if plaintext copies (backups, notes, old commits) remain. Use `no_log: true` on tasks that would print secrets.

### Facts and conditionals
- Before tasks run, Ansible gathers facts (`ansible_os_family`, `ansible_hostname`, ...). Use them in `when:` conditions and templates.
- `when:` skips a task unless the expression is true; `loop:` repeats a task over a list with `item`; `register:` stores a task result for later tasks.
- Keep playbooks readable: name every task, one purpose per task, and prefer variables over copy-pasted values.

## Command toolkit

| Command | Use |
|---|---|
| `ansible all -m ping` | Connectivity and Python check on every host |
| `ansible HOST -m setup -a 'filter=ansible_os*'` | Show gathered facts |
| `ansible-inventory --list` / `--host NAME` | Inspect parsed inventory and merged host variables |
| `ansible-playbook site.yml --syntax-check` | Parse the playbook without running it |
| `ansible-playbook site.yml --check --diff` | Dry run showing file changes |
| `ansible-playbook site.yml --list-tasks` | Show the tasks (and role prefixes) that would run |
| `ansible-playbook site.yml -e key=value --limit web1` | One-off variable, one host |
| `ansible-doc ansible.builtin.copy` | Module parameters and examples, offline |
| `ansible-config dump --only-changed` | Which settings differ from defaults |
| `ansible-vault view FILE` / `encrypt FILE` | Read or protect secrets |
| `ansible-galaxy init NAME` | Create a role skeleton |

## Common failure patterns
- YAML errors: tabs, mismatched indentation, unquoted values containing `: ` or starting with `{`. The error message names the line, but the real mistake is often just above it.
- "No hosts matched": a typo in `hosts:` or `--limit`. Ansible only warns and exits 0, so read the output.
- Unsupported parameter or mutually exclusive arguments: check `ansible-doc` for the module.
- File modes written as `644` instead of the string `"0644"` (YAML reads a number, not octal).
- `shell`/`command` for things a module does, causing constant `changed` and duplicated lines.
- Variables not applied: wrong precedence, group/host vars directories next to the wrong file, role `vars/` shadowing `defaults/`.
- Handler never runs (nothing changed, or the name in `notify` does not match) or runs restarts every time.
- Vault errors: wrong password file, same vault id given twice, secrets copied elsewhere in plaintext.

## Troubleshooting method
1. Confirm what Ansible reads: `ansible --version` (config file), `ansible-inventory --graph`.
2. Prove connectivity with `ansible all -m ping`, then a syntax check.
3. Run with `-v` or `-vvv`, and `--check --diff` to see intent without changes.
4. Isolate: `--limit`, `--tags`, or temporarily a single task with `--start-at-task`.
5. Inspect variables: `ansible-inventory --host NAME`, or a `debug: var=` task.
6. Fix, then run twice: first run converges, second run must report `changed=0`.

## Good habits
- Keep the project in git; review diffs of playbooks like any other code.
- Test on a throwaway host or with `--check` first, and limit the blast radius with `--limit`.
- Keep roles small and generic; put environment differences in inventory variables.

## Practice
Run `./sad list` and filter on topic `configuration-management`:
- an01: first contact with a broken project
- an02: a playbook that will not run
- an03: make a playbook idempotent
- an04: templates and handlers
- an05: refactor into a role
- an06: protect a secret with vault

## Going further
- https://docs.ansible.com/ansible/latest/getting_started/index.html
- https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_variables.html (precedence)
- https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_handlers.html
- https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_templating.html
- https://docs.ansible.com/ansible/latest/tips_tricks/ansible_tips_tricks.html
- https://docs.ansible.com/ansible/latest/vault_guide/index.html
