# shellcheck shell=bash
# Sourced by the suite runner and standalone smoke test. A caller may run
# either from a Git hook or with command-line (-c) configuration exported.
unset GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
unset GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_TEMPLATE_DIR
unset GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_DEFAULT_HASH
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=file
