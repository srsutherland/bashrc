# bashrc
bashrc, vimrc, and other config files

Clone and set up (asks before installing anything; safe to re-run):

    git clone https://github.com/srsutherland/bashrc.git && ./bashrc/bootstrap.sh

Bash settings live in `config/bash/`, linked to `~/.config/bash/`. `~/.bashrc` loads its `*.sh` files in order.
For settings only one machine should have, add an untracked `*-local.sh` file there, e.g. `15-env-local.sh`.
