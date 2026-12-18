#!/bin/bash
set -euo pipefail

development=/home/sky/Development
aix_home=$development/AIX
work_dir=$(pwd -P)
original_dir=$work_dir

case "$work_dir" in
    /home/sky/Work/AIX|/home/sky/Work/AIX/*)
        work_dir=$aix_home${work_dir#/home/sky/Work/AIX}
        ;;
    /home/sky/Work/Projects|/home/sky/Work/Projects/*)
        work_dir=$development/Projects${work_dir#/home/sky/Work/Projects}
        ;;
esac

if [[ -x $aix_home/bin/aix-mcp ]]; then
    cd -- "$work_dir"
    export AIX_HOME="$aix_home"
    exec "$aix_home/bin/aix-mcp"
fi

# A marker in DEV's home must not assign a project to an unscoped remote client.
marker_dir=$original_dir
while true; do
    for marker in "$marker_dir"/.*.aix; do
        if [[ -f $marker ]]; then
            break 2
        fi
    done
    if [[ $marker_dir == / ]]; then
        work_dir=$development/aix-tmp
        break
    fi
    marker_dir=${marker_dir%/*}
    marker_dir=${marker_dir:-/}
done

printf -v remote_command 'cd -- %q && export AIX_HOME=%q && exec %q' \
    "$work_dir" "$aix_home" "$aix_home/bin/aix-mcp"
exec ssh -T -F /home/sky/.ssh/config -i /home/sky/.ssh/id_ed25519 \
    -o UserKnownHostsFile=/home/sky/.ssh/known_hosts \
    -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5 \
    dev-ts "$remote_command"
