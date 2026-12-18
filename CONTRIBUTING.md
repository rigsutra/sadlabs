# Contributing to SadLabs

New scenarios are the most useful contribution. Bug fixes, clearer hints, and dashboard
improvements are welcome too.

## Adding a scenario

1. Pick a topic folder in `scenarios/` (or propose a new one) and the next free ID, for example `nw06`.
2. Create `scenarios/<NN-topic>/<id>-<short-slug>.sh`. Copy a similar scenario as a starting point.
3. Fill in the variables: `ID TOPIC LEVEL (easy|medium|hard|master) TYPE (fix|do|project) TIME (minutes) TITLE DESC HINTS SOLUTION`.
4. Write three functions. They run as root inside the container:
   - `setup()` breaks the server. For "do" tasks, store the answer with `expect "<answer>"`.
   - `check()` verifies the fix with `need "description" command...` and/or `check_answer`.
   - `solve()` is the reference fix. It's shown by `./sad solution` and used by the self-test.
5. Verify it: `./sad selftest <id>`. The check must fail after `setup` and pass after `solve`.
6. Play it once yourself with `./sad start <id>` to make sure the task text is clear.
7. Regenerate the catalogue: `./sad catalog`.
8. New topic? Add it to a stage in `curriculum.txt` and write `lessons/<topic>.md`
   (sections: Concepts, Command toolkit, Common failure patterns, Practice, Going further).
   Lessons teach concepts; they must not reuse a scenario's exact names, paths or fix.

Capstone projects (`LEVEL=master`, `TYPE=project`) group their checks with `milestone "1. Name"`, so
learners see partial progress. Test real behaviour rather than config text where you can (cp03 uses a
network namespace as an outside client, for example).

Helpers from `image/lib.sh`: `need`, `ok`, `bad`, `expect`, `check_answer`, `mkdisk /mount sizeMB`
(a real ext4 loop disk), `wait_port <port>`, and `milestone` for projects.

## Guidelines

- **Original content only.** Don't copy scenarios, text, or names from other platforms.
- **One clear goal.** The checker must test the outcome, not one particular way of getting there.
- **No answer leaks.** Watch for process command lines, journal entries, or file names that give it away.
- **Realistic.** Prefer problems you've actually seen in production or on-call.
- **Teach.** `SOLUTION` should explain *why* it broke, not just list commands.
- Read [AGENTS.md](AGENTS.md) for gotchas (Bash 3.2 on the host, `pgrep` self-matching, startup races).

## Pull requests

Include the scenario ID(s) and the `./sad selftest` output in the PR description.
