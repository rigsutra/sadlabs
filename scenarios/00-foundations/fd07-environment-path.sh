ID=fd07; TOPIC=foundations; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Environment and PATH: 'deploytool: command not found'"
DESC="The command 'deploytool' is installed in /opt/deploytool/bin, but typing it gives
'command not found' because that directory is not in the PATH. The tool also
needs the environment variable APP_ENV set to 'staging'.

Task: for the user admin, make both settings permanent so that every NEW login
shell can run 'deploytool' and has APP_ENV=staging.

Check: sadcheck

Commands that help:
  echo \$PATH          show the directories searched for commands
  command -v NAME     show where a command is found (empty if not)
  export VAR=value    set a variable for the current shell and its children
  ~/.profile          file read by login shells: put permanent exports there
  source ~/.profile   re-read a file in the current shell
  bash -l             start a new login shell to test"
HINTS=("Add lines like: export PATH=\"\$PATH:/some/dir\" to ~/.profile, then test in a fresh login shell with 'bash -lc \"command -v deploytool\"'.")
SOLUTION="PATH is a colon-separated list of directories the shell searches for commands. Typing 'export' in a
terminal only lasts for that shell, so add the lines to ~/.profile (read by login shells):
  export PATH=\"\$PATH:/opt/deploytool/bin\"
  export APP_ENV=staging
Test with: bash -lc 'command -v deploytool; echo \$APP_ENV'."
setup() {
  mkdir -p /opt/deploytool/bin
  printf '#!/bin/bash\necho "deploytool running in ${APP_ENV:-unset}"\n' > /opt/deploytool/bin/deploytool
  chmod 755 /opt/deploytool/bin/deploytool
}
check() {
  need "admin login shell finds deploytool" sudo -u admin bash -lc 'command -v deploytool'
  need "admin login shell has APP_ENV=staging" sudo -u admin bash -lc '[ "$APP_ENV" = staging ]'
}
solve() { printf 'export PATH="$PATH:/opt/deploytool/bin"\nexport APP_ENV=staging\n' >> /home/admin/.profile; }
